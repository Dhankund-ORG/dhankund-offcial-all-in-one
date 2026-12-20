// Official Website Career Applications module.
//
// - Public POST /api/v1/career-applications (supports multipart/form-data with optional
//   PDF/DOC/DOCX resume uploaded to R2 under private career_resumes/, or JSON).
// - Rate-limited by IP + honeypot protected + sends email notification to info@dhankund.com.
// - CRM Admin-only listing, status update, and delete routes.

import { all, first, run, insertRow, updateRow, nowIso, randomId } from './db.js';
import { sendEmail, isEmailConfigured } from './email.js';

export const CAREER_APPLICATION_STATUSES = ['New', 'Shortlisted', 'Interview Scheduled', 'Hired', 'Rejected'];
const MAX_RESUME_BYTES = 5 * 1024 * 1024; // 5 MB
const ALLOWED_RESUME_EXTS = new Set(['pdf', 'doc', 'docx']);

let careersSchemaEnsured = false;

export function resetCareersSchemaCache() {
  careersSchemaEnsured = false;
}

export async function ensureCareersSchema(env) {
  if (careersSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS career_applications (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      mobile TEXT NOT NULL,
      email TEXT NOT NULL,
      city TEXT,
      position TEXT NOT NULL,
      experience TEXT,
      current_ctc TEXT,
      expected_ctc TEXT,
      notice_period TEXT,
      resume_url TEXT,
      resume_filename TEXT,
      cover_note TEXT,
      status TEXT NOT NULL DEFAULT 'New',
      remarks TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_career_apps_created ON career_applications (created_at DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_career_apps_status ON career_applications (status)');
    careersSchemaEnsured = true;
  } catch (err) {
    console.error('ensureCareersSchema warning:', err && err.message);
  }
}

function sanitizeFilename(name) {
  return String(name || 'resume.pdf')
    .replace(/[^a-zA-Z0-9._-]/g, '_')
    .replace(/_+/g, '_')
    .slice(0, 80);
}

function escapeHtml(s) {
  return String(s || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

export function registerCareerRoutes(app, deps) {
  const {
    requireAdmin,
    requireStrictAdmin,
    requirePrimaryAdmin,
    checkClientIpBlocked,
    extractCount,
    readJson,
    notifyAdmins,
  } = deps;

  // Public Career Application Submission (supports multipart/form-data OR JSON)
  app.post('/api/v1/career-applications', async function (c) {
    await ensureCareersSchema(c.env);

    const ipCheck = await checkClientIpBlocked(c);
    if (ipCheck.blocked) {
      return c.json({
        error: ipCheck.permanent
          ? 'Access permanently blocked.'
          : 'Too many requests. Please try again later.',
      }, 429);
    }

    const contentType = (c.req.header('Content-Type') || '').toLowerCase();
    let fields = {};
    let resumeFile = null;

    if (contentType.includes('multipart/form-data')) {
      try {
        const fd = await c.req.formData();
        for (const [k, v] of fd.entries()) {
          if (v && typeof v === 'object' && typeof v.arrayBuffer === 'function') {
            if (k === 'resume' && v.size > 0) resumeFile = v;
          } else {
            fields[k] = String(v == null ? '' : v);
          }
        }
      } catch (err) {
        return c.json({ error: 'Invalid form submission.' }, 400);
      }
    } else {
      fields = await readJson(c);
    }

    // Honeypot check
    if (fields.website || fields.bot_trap) {
      return c.json({ error: 'Request rejected.' }, 403);
    }

    // IP Rate Limit: max 8 career applications per 30 minutes
    const clientIp = ipCheck.ip;
    const thirtyMinAgo = new Date(Date.now() - 30 * 60 * 1000).toISOString();
    if (clientIp && clientIp !== 'unknown') {
      try {
        const row = await first(
          c.env,
          "SELECT COUNT(*) AS cnt FROM ip_security_logs WHERE ip = ? AND action = 'career-apply' AND created_at >= ?",
          [clientIp, thirtyMinAgo]
        );
        if (extractCount(row) >= 8) {
          return c.json({ error: 'Too many applications from this network. Please try again later.' }, 429);
        }
        await run(
          c.env,
          'INSERT INTO ip_security_logs (id, ip, email, user_agent, country, action, status, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [
            randomId(),
            clientIp,
            String(fields.email || '').slice(0, 100),
            (c.req.header('user-agent') || 'Unknown').slice(0, 150),
            (c.req.header('cf-ipcountry') || 'IN').toUpperCase(),
            'career-apply',
            'allowed',
            nowIso(),
          ]
        );
      } catch (e) {
        console.error('career-apply rate limit warning:', e && e.message);
      }
    }

    const name = String(fields.name || fields.full_name || '').trim().slice(0, 120);
    const mobile = String(fields.mobile || fields.phone || '').trim().slice(0, 20);
    const email = String(fields.email || '').trim().toLowerCase().slice(0, 150);
    const city = String(fields.city || fields.location || '').trim().slice(0, 100) || null;
    const position = String(fields.position || fields.role || '').trim().slice(0, 140);
    const experience = String(fields.experience || '').trim().slice(0, 80) || null;
    const currentCtc = String(fields.current_ctc || fields.currentCtc || '').trim().slice(0, 60) || null;
    const expectedCtc = String(fields.expected_ctc || fields.expectedCtc || '').trim().slice(0, 60) || null;
    const noticePeriod = String(fields.notice_period || fields.noticePeriod || '').trim().slice(0, 60) || null;
    const coverNote = String(fields.cover_note || fields.coverNote || fields.message || '').trim().slice(0, 2000) || null;

    if (!name || !mobile || !email || !position) {
      return c.json({ error: 'Name, Mobile Number, Email, and Position are required.' }, 400);
    }
    const digits = mobile.replace(/\D/g, '');
    if (digits.length < 10 || digits.length > 15) {
      return c.json({ error: 'Please enter a valid 10-digit mobile number.' }, 400);
    }
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) {
      return c.json({ error: 'Please enter a valid email address.' }, 400);
    }

    let resumeUrl = null;
    let resumeFilename = null;

    if (resumeFile) {
      if (resumeFile.size > MAX_RESUME_BYTES) {
        return c.json({ error: 'Resume file must be 5 MB or smaller.' }, 413);
      }
      const cleanName = sanitizeFilename(resumeFile.name || 'resume.pdf');
      const ext = cleanName.includes('.') ? cleanName.split('.').pop().toLowerCase() : '';
      if (!ALLOWED_RESUME_EXTS.has(ext)) {
        return c.json({ error: 'Only PDF, DOC, or DOCX resume files are allowed.' }, 415);
      }
      const key = `career_resumes/${Date.now()}_${randomId()}_${cleanName}`;
      const mimeMap = {
        pdf: 'application/pdf',
        doc: 'application/msword',
        docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      };
      if (c.env.R2_BUCKET) {
        const bytes = await resumeFile.arrayBuffer();
        await c.env.R2_BUCKET.put(key, bytes, {
          httpMetadata: { contentType: mimeMap[ext] || 'application/octet-stream' },
          customMetadata: { owner: 'career_applicant', visibility: 'private' },
        });
        resumeUrl = '/api/v1/download/' + encodeURIComponent(key);
        resumeFilename = cleanName;
      }
    }

    const id = 'car_' + randomId();
    const now = nowIso();
    const row = {
      id,
      name,
      mobile,
      email,
      city,
      position,
      experience,
      current_ctc: currentCtc,
      expected_ctc: expectedCtc,
      notice_period: noticePeriod,
      resume_url: resumeUrl,
      resume_filename: resumeFilename,
      cover_note: coverNote,
      status: 'New',
      remarks: null,
      created_at: now,
      updated_at: now,
    };

    await insertRow(c.env, 'career_applications', row);

    const bgTasks = [];
    if (notifyAdmins) {
      bgTasks.push(
        notifyAdmins(
          c.env,
          'New Job Application',
          `${name} applied for ${position}${city ? ' (' + city + ')' : ''}.`
        ).catch(() => {})
      );
    }
    if (isEmailConfigured(c.env)) {
      const hrRecipient = (c.env.CAREER_EMAIL || c.env.ADMIN_EMAIL || 'info@dhankund.com').toString().trim();
      const htmlBody = `
        <h2>New Career Application — Dhankund Global Private Limited</h2>
        <p><strong>Position:</strong> ${escapeHtml(position)}</p>
        <p><strong>Candidate:</strong> ${escapeHtml(name)}</p>
        <p><strong>Mobile:</strong> ${escapeHtml(mobile)}</p>
        <p><strong>Email:</strong> ${escapeHtml(email)}</p>
        ${city ? `<p><strong>City:</strong> ${escapeHtml(city)}</p>` : ''}
        ${experience ? `<p><strong>Experience:</strong> ${escapeHtml(experience)}</p>` : ''}
        ${currentCtc ? `<p><strong>Current CTC:</strong> ${escapeHtml(currentCtc)}</p>` : ''}
        ${expectedCtc ? `<p><strong>Expected CTC:</strong> ${escapeHtml(expectedCtc)}</p>` : ''}
        ${noticePeriod ? `<p><strong>Notice Period:</strong> ${escapeHtml(noticePeriod)}</p>` : ''}
        ${resumeFilename ? `<p><strong>Resume Attached:</strong> ${escapeHtml(resumeFilename)} (View in CRM Career Applications)</p>` : ''}
        ${coverNote ? `<p><strong>Cover Note:</strong><br/>${escapeHtml(coverNote).replace(/\n/g, '<br/>')}</p>` : ''}
      `;
      bgTasks.push(
        sendEmail(c.env, {
          to: hrRecipient,
          subject: `Career Application: ${position} — ${name}`,
          html: htmlBody,
        }).catch((err) => console.error('career email warning:', err && err.message))
      );
    }
    if (c.executionCtx && c.executionCtx.waitUntil && bgTasks.length) {
      c.executionCtx.waitUntil(Promise.allSettled(bgTasks));
    }

    return c.json({
      success: true,
      id,
      message: 'Your job application has been submitted successfully. Our HR team will contact you soon.',
    }, 201);
  });

  // CRM Admin-only list of career applications
  app.get('/api/v1/career-applications', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureCareersSchema(c.env);
    const statusFilter = (c.req.query('status') || '').trim();
    let rows = await all(c.env, 'SELECT * FROM career_applications ORDER BY created_at DESC');
    if (statusFilter && statusFilter.toLowerCase() !== 'all') {
      rows = (rows || []).filter((r) => String(r.status || '').toLowerCase() === statusFilter.toLowerCase());
    }
    return c.json({ applications: rows || [] });
  });

  app.patch('/api/v1/career-applications/:id/status', requireAdmin, requireStrictAdmin, async function (c) {
    await ensureCareersSchema(c.env);
    const id = c.req.param('id');
    const existing = await first(c.env, 'SELECT id FROM career_applications WHERE id = ?', [id]);
    if (!existing) return c.json({ error: 'Application not found' }, 404);
    const b = await readJson(c);
    const status = String(b.status || 'New').trim();
    const remarks = b.remarks !== undefined ? String(b.remarks || '').trim().slice(0, 1000) : undefined;
    const patch = { status, updated_at: nowIso() };
    if (remarks !== undefined) patch.remarks = remarks || null;
    await updateRow(c.env, 'career_applications', 'id', id, patch);
    const fresh = await first(c.env, 'SELECT * FROM career_applications WHERE id = ?', [id]);
    return c.json({ success: true, application: fresh });
  });

  app.delete('/api/v1/career-applications/:id', requireAdmin, requirePrimaryAdmin, async function (c) {
    await ensureCareersSchema(c.env);
    const id = c.req.param('id');
    await run(c.env, 'DELETE FROM career_applications WHERE id = ?', [id]);
    return c.json({ success: true });
  });
}
