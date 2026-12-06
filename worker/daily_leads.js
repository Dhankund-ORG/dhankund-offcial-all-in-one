// Daily Leads module (CRM-only quick lead intake, attachments & call recordings,
// rich filtering, and one-click conversion into Loan Pipelines).

import { all, first, run, insertRow, updateRow, safeJson, nowIso, randomId } from './db.js';
import { isSafeFileKey, normalizeFileKey } from './files.js';

export const DAILY_LEAD_STATUSES = [
  'New',
  'Follow-up',
  'Interested',
  'Not Interested',
  'Converted',
];

export const DAILY_LEAD_ATTACHMENT_KINDS = ['document', 'call_recording'];
export const MAX_LEAD_ATTACHMENTS = 25;

let dailyLeadsSchemaEnsured = false;

export async function ensureDailyLeadsSchema(env) {
  if (dailyLeadsSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS daily_leads (
      id TEXT PRIMARY KEY,
      lead_id TEXT,
      name TEXT NOT NULL,
      mobile_no TEXT NOT NULL,
      loan_amount TEXT,
      loan_type TEXT,
      referred_by TEXT,
      description TEXT,
      next_followup_at TEXT,
      status TEXT NOT NULL DEFAULT 'New',
      attachments_json TEXT,
      converted_loan_id TEXT,
      converted_at TEXT,
      created_by TEXT,
      created_by_name TEXT,
      assigned_to TEXT,
      created_at TEXT,
      updated_at TEXT
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_status ON daily_leads (status)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_followup ON daily_leads (next_followup_at)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_created ON daily_leads (created_at)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_daily_leads_mobile ON daily_leads (mobile_no)');
    dailyLeadsSchemaEnsured = true;
  } catch (err) {
    console.error('ensureDailyLeadsSchema warning:', err && err.message);
  }
}

export function resetDailyLeadsSchemaCache() {
  dailyLeadsSchemaEnsured = false;
}

export function normalizeStatus(raw) {
  const s = String(raw == null ? '' : raw).trim().toLowerCase();
  for (const status of DAILY_LEAD_STATUSES) {
    if (status.toLowerCase() === s) return status;
  }
  return 'New';
}

export function isValidAttachmentUrl(rawUrl) {
  const u = String(rawUrl == null ? '' : rawUrl).trim();
  if (!u || u.length > 1024) return false;
  if (u.startsWith('/api/v1/download/')) {
    const encoded = u.slice('/api/v1/download/'.length).split('?')[0];
    try {
      return isSafeFileKey(normalizeFileKey(decodeURIComponent(encoded)));
    } catch (_) {
      return isSafeFileKey(normalizeFileKey(encoded));
    }
  }
  if (/^https?:\/\//i.test(u)) return true;
  return false;
}

export function normalizeAttachments(raw) {
  if (!Array.isArray(raw)) return [];
  const out = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const url = String(item.url || '').trim();
    if (!isValidAttachmentUrl(url)) continue;
    const kindRaw = String(item.kind || 'document').trim().toLowerCase();
    const kind = DAILY_LEAD_ATTACHMENT_KINDS.includes(kindRaw) ? kindRaw : 'document';
    const name = String(item.name || (kind === 'call_recording' ? 'Call Recording' : 'Document')).trim().slice(0, 180);
    const mime = String(item.mime || '').trim().slice(0, 120) || null;
    const sizeNum = Number(item.size);
    const size = Number.isFinite(sizeNum) && sizeNum >= 0 ? Math.floor(sizeNum) : null;
    out.push({
      id: String(item.id || randomId()),
      kind: kind,
      name: name,
      url: url,
      mime: mime,
      size: size,
      uploaded_at: String(item.uploaded_at || nowIso()),
    });
    if (out.length >= MAX_LEAD_ATTACHMENTS) break;
  }
  return out;
}

export function normalizeDailyLeadInput(body, options) {
  const opts = options || {};
  const b = body && typeof body === 'object' ? body : {};
  const name = b.name != null ? String(b.name).trim().slice(0, 160) : undefined;
  const mobileNo = b.mobile_no != null
    ? String(b.mobile_no).trim().slice(0, 32)
    : (b.mobile != null ? String(b.mobile).trim().slice(0, 32) : undefined);

  if (!opts.partial) {
    if (!name) return { error: 'Lead name is required' };
    if (!mobileNo) return { error: 'Mobile number is required' };
    const digits = mobileNo.replace(/\D/g, '');
    if (digits.length < 10) return { error: 'Mobile number must have at least 10 digits' };
  } else if (mobileNo !== undefined && mobileNo !== '') {
    const digits = mobileNo.replace(/\D/g, '');
    if (digits.length < 10) return { error: 'Mobile number must have at least 10 digits' };
  }

  const out = {};
  if (name !== undefined) out.name = name;
  if (mobileNo !== undefined) out.mobile_no = mobileNo;
  if (b.loan_amount !== undefined) out.loan_amount = String(b.loan_amount == null ? '' : b.loan_amount).trim().slice(0, 64) || null;
  if (b.loan_type !== undefined) out.loan_type = String(b.loan_type == null ? '' : b.loan_type).trim().slice(0, 80) || null;
  if (b.referred_by !== undefined) out.referred_by = String(b.referred_by == null ? '' : b.referred_by).trim().slice(0, 160) || null;
  if (b.description !== undefined) out.description = String(b.description == null ? '' : b.description).trim().slice(0, 4000) || null;
  if (b.next_followup_at !== undefined) {
    const rawFollowup = String(b.next_followup_at == null ? '' : b.next_followup_at).trim();
    if (!rawFollowup) {
      out.next_followup_at = null;
    } else {
      const parsed = new Date(rawFollowup);
      if (Number.isNaN(parsed.getTime())) {
        return { error: 'Invalid next_followup_at timestamp' };
      }
      out.next_followup_at = parsed.toISOString();
    }
  }
  if (b.status !== undefined) out.status = normalizeStatus(b.status);
  if (b.assigned_to !== undefined) out.assigned_to = String(b.assigned_to == null ? '' : b.assigned_to).trim().slice(0, 120) || null;
  if (b.attachments !== undefined) {
    out.attachments_json = JSON.stringify(normalizeAttachments(b.attachments));
  }
  return { data: out };
}

export function rowToDailyLead(row) {
  if (!row) return null;
  const attachments = safeJson(row.attachments_json, []);
  return {
    id: row.id,
    lead_id: row.lead_id || null,
    name: row.name || '',
    mobile_no: row.mobile_no || '',
    loan_amount: row.loan_amount || '',
    loan_type: row.loan_type || '',
    referred_by: row.referred_by || '',
    description: row.description || '',
    next_followup_at: row.next_followup_at || null,
    status: row.status || 'New',
    attachments: Array.isArray(attachments) ? attachments : [],
    converted_loan_id: row.converted_loan_id || null,
    converted_at: row.converted_at || null,
    created_by: row.created_by || null,
    created_by_name: row.created_by_name || null,
    assigned_to: row.assigned_to || null,
    created_at: row.created_at || null,
    updated_at: row.updated_at || null,
  };
}

export function buildConvertedLoanPayload(lead, context) {
  const ctx = context || {};
  const overrides = ctx.overrides || {};
  const attachments = Array.isArray(lead.attachments)
    ? lead.attachments
    : safeJson(lead.attachments_json, []);

  const docsMap = Object.assign({}, overrides.applicant_documents && typeof overrides.applicant_documents === 'object' ? overrides.applicant_documents : {});
  let docIdx = 1;
  let audioIdx = 1;
  for (const att of attachments) {
    if (!att || !att.url) continue;
    if (att.kind === 'call_recording') {
      docsMap['daily_lead_call_recording_' + audioIdx] = att.url;
      audioIdx += 1;
    } else {
      docsMap['daily_lead_document_' + docIdx] = att.url;
      docIdx += 1;
    }
  }
  if (lead.description && String(lead.description).trim()) {
    docsMap.daily_lead_notes = String(lead.description).trim();
  }

  const hasDocs = Object.keys(docsMap).length > 0;
  const referrerLabel = String(lead.referred_by || '').trim() || 'Daily Lead';

  return Object.assign({}, overrides, {
    lead_id: ctx.leadId || lead.lead_id || null,
    referral_id: null,
    referrer_id: lead.created_by || 'admin',
    referrer_name: overrides.referrer_name || referrerLabel,
    loan_type: overrides.loan_type || lead.loan_type || 'Personal Loan',
    full_name: overrides.full_name || lead.name || '',
    mobile_number: overrides.mobile_number || lead.mobile_no || '',
    email: overrides.email || '',
    loan_amount: overrides.loan_amount || lead.loan_amount || '',
    applicant_documents: hasDocs ? docsMap : null,
    status: overrides.status || 'Pending',
  });
}

export function registerDailyLeadsRoutes(app, deps) {
  const {
    requireAdmin,
    requirePrimaryAdmin,
    readJson,
    ensureLoanSchema,
    ensureReferralSchema,
    generateUniqueLeadId,
    loanColumns,
    rowToLoan,
  } = deps;
  const deleteGuard = requirePrimaryAdmin || requireAdmin;

  app.get('/api/v1/daily-leads', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const status = (c.req.query('status') || '').trim();
    const loanType = (c.req.query('loan_type') || '').trim();
    const search = (c.req.query('search') || '').trim().toLowerCase();
    const rows = await all(c.env, 'SELECT * FROM daily_leads ORDER BY created_at DESC');
    let leads = rows.map(rowToDailyLead);
    if (status && status.toLowerCase() !== 'all') {
      const target = status.toLowerCase();
      leads = leads.filter(function (l) { return (l.status || '').toLowerCase() === target; });
    }
    if (loanType && loanType.toLowerCase() !== 'all') {
      const target = loanType.toLowerCase();
      leads = leads.filter(function (l) { return (l.loan_type || '').toLowerCase() === target; });
    }
    if (search) {
      leads = leads.filter(function (l) {
        return (l.name || '').toLowerCase().includes(search) ||
          (l.mobile_no || '').toLowerCase().includes(search) ||
          (l.referred_by || '').toLowerCase().includes(search) ||
          (l.description || '').toLowerCase().includes(search) ||
          (l.lead_id || '').toLowerCase().includes(search);
      });
    }
    return c.json(leads);
  });

  app.get('/api/v1/daily-leads/:id', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const row = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [c.req.param('id')]);
    if (!row) return c.json({ error: 'Daily lead not found' }, 404);
    return c.json(rowToDailyLead(row));
  });

  app.post('/api/v1/daily-leads', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    await ensureLoanSchema(c.env);
    await ensureReferralSchema(c.env);
    const me = c.get('user');
    const body = await readJson(c);
    const parsed = normalizeDailyLeadInput(body, { partial: false });
    if (parsed.error) return c.json({ error: parsed.error }, 400);

    const now = nowIso();
    const id = randomId();
    const leadId = await generateUniqueLeadId(c.env, new Date());
    const data = parsed.data;
    const row = {
      id: id,
      lead_id: leadId,
      name: data.name,
      mobile_no: data.mobile_no,
      loan_amount: data.loan_amount || null,
      loan_type: data.loan_type || 'Personal Loan',
      referred_by: data.referred_by || null,
      description: data.description || null,
      next_followup_at: data.next_followup_at || null,
      status: data.status || 'New',
      attachments_json: data.attachments_json || '[]',
      converted_loan_id: null,
      converted_at: null,
      created_by: me.sub || null,
      created_by_name: me.name || me.email || 'CRM Staff',
      assigned_to: data.assigned_to || me.sub || null,
      created_at: now,
      updated_at: now,
    };
    await insertRow(c.env, 'daily_leads', row);
    return c.json({ success: true, id: id, lead_id: leadId, lead: rowToDailyLead(row) }, 201);
  });

  app.put('/api/v1/daily-leads/:id', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);

    const body = await readJson(c);
    const parsed = normalizeDailyLeadInput(body, { partial: true });
    if (parsed.error) return c.json({ error: parsed.error }, 400);

    const patch = Object.assign({}, parsed.data, { updated_at: nowIso() });
    if (Object.keys(patch).length > 0) {
      await updateRow(c.env, 'daily_leads', 'id', id, patch);
    }
    const updated = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true, lead: rowToDailyLead(updated) });
  });

  app.patch('/api/v1/daily-leads/:id/status', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);

    const body = await readJson(c);
    const patch = { updated_at: nowIso() };
    if (body.status !== undefined) patch.status = normalizeStatus(body.status);
    if (body.next_followup_at !== undefined) {
      const rawFollowup = String(body.next_followup_at == null ? '' : body.next_followup_at).trim();
      if (!rawFollowup) {
        patch.next_followup_at = null;
      } else {
        const parsed = new Date(rawFollowup);
        if (Number.isNaN(parsed.getTime())) return c.json({ error: 'Invalid next_followup_at timestamp' }, 400);
        patch.next_followup_at = parsed.toISOString();
      }
    }
    await updateRow(c.env, 'daily_leads', 'id', id, patch);
    const updated = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true, lead: rowToDailyLead(updated) });
  });

  app.delete('/api/v1/daily-leads/:id', deleteGuard, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM daily_leads WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Daily lead not found' }, 404);
    await run(c.env, 'DELETE FROM daily_leads WHERE id = ?', [id]);
    return c.json({ success: true });
  });

  // One-click conversion from Daily Lead into Loan Pipelines (loan_applications).
  app.post('/api/v1/daily-leads/:id/convert-to-loan', requireAdmin, async function (c) {
    await ensureDailyLeadsSchema(c.env);
    await ensureLoanSchema(c.env);
    await ensureReferralSchema(c.env);
    const id = c.req.param('id');
    const leadRow = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    if (!leadRow) return c.json({ error: 'Daily lead not found' }, 404);

    // Idempotent guard: never create duplicate loan applications for the same lead.
    if (leadRow.converted_loan_id) {
      const existingLoan = await first(c.env, 'SELECT * FROM loan_applications WHERE id = ?', [leadRow.converted_loan_id]);
      if (existingLoan) {
        return c.json({
          success: true,
          already_converted: true,
          loan_id: existingLoan.id,
          lead_id: existingLoan.lead_id || leadRow.lead_id,
          loan: rowToLoan(existingLoan),
          lead: rowToDailyLead(leadRow),
        });
      }
    }

    const overrides = await readJson(c);
    const now = nowIso();
    const loanId = randomId();
    const leadId = (leadRow.lead_id && String(leadRow.lead_id).trim())
      ? String(leadRow.lead_id).trim()
      : await generateUniqueLeadId(c.env, leadRow.created_at ? new Date(leadRow.created_at) : new Date());

    const lead = rowToDailyLead(leadRow);
    const loanPayload = buildConvertedLoanPayload(lead, { loanId: loanId, leadId: leadId, now: now, overrides: overrides });
    const rowToInsert = Object.assign({ id: loanId, submitted_at: now, updated_at: now }, loanColumns(loanPayload));
    await insertRow(c.env, 'loan_applications', rowToInsert);

    await updateRow(c.env, 'daily_leads', 'id', id, {
      status: 'Converted',
      lead_id: leadId,
      converted_loan_id: loanId,
      converted_at: now,
      updated_at: now,
    });

    const updatedLead = await first(c.env, 'SELECT * FROM daily_leads WHERE id = ?', [id]);
    return c.json({
      success: true,
      already_converted: false,
      loan_id: loanId,
      lead_id: leadId,
      loan: rowToLoan(rowToInsert),
      lead: rowToDailyLead(updatedLead),
    }, 201);
  });
}
