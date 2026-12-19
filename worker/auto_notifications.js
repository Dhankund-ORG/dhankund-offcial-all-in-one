import { all, first, run, insertRow, nowIso, randomId } from './db.js';
import { sendFcm } from './fcm.js';

let autoNotifySchemaEnsured = false;

export async function ensureAutoNotificationSchema(env) {
  if (autoNotifySchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS user_notifications (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      category TEXT NOT NULL,
      title TEXT NOT NULL,
      body TEXT NOT NULL,
      action_route TEXT,
      is_read INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_user_notifications_user ON user_notifications (user_id, created_at DESC)');
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_user_notifications_unread ON user_notifications (user_id, is_read)');

    await run(env, `CREATE TABLE IF NOT EXISTS auto_notification_log (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      category TEXT NOT NULL,
      channel TEXT NOT NULL,
      sent_at TEXT NOT NULL,
      status TEXT NOT NULL,
      error_message TEXT
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_auto_notif_log_lookup ON auto_notification_log (user_id, category, sent_at DESC)');

    await run(env, `CREATE TABLE IF NOT EXISTS auto_notification_settings (
      key TEXT PRIMARY KEY,
      value TEXT,
      updated_at TEXT
    )`);

    autoNotifySchemaEnsured = true;
  } catch (err) {
    console.error('ensureAutoNotificationSchema warning:', err);
  }
}

export const DEFAULT_AUTO_NOTIFY_SETTINGS = {
  enabled: true,
  kycBankEnabled: true,
  bankerPolicyEnabled: true,
  cooldownHours: 24,
  sendHourIst: 10, // 10:00 AM - 11:59 AM IST window for daily cron runs
};

export async function loadAutoNotifySettings(env) {
  await ensureAutoNotificationSchema(env);
  const rows = await all(env, 'SELECT key, value FROM auto_notification_settings');
  const map = new Map((rows || []).map((r) => [r.key, r.value]));
  const parseBool = (k, def) => {
    if (!map.has(k)) return def;
    const v = String(map.get(k)).toLowerCase();
    return v === 'true' || v === '1';
  };
  const parseIntVal = (k, def, min, max) => {
    if (!map.has(k)) return def;
    const n = parseInt(map.get(k), 10);
    if (Number.isNaN(n)) return def;
    return Math.max(min, Math.min(max, n));
  };
  return {
    enabled: parseBool('enabled', DEFAULT_AUTO_NOTIFY_SETTINGS.enabled),
    kycBankEnabled: parseBool('kyc_bank_enabled', DEFAULT_AUTO_NOTIFY_SETTINGS.kycBankEnabled),
    bankerPolicyEnabled: parseBool('banker_policy_enabled', DEFAULT_AUTO_NOTIFY_SETTINGS.bankerPolicyEnabled),
    cooldownHours: parseIntVal('cooldown_hours', DEFAULT_AUTO_NOTIFY_SETTINGS.cooldownHours, 1, 168),
    sendHourIst: parseIntVal('send_hour_ist', DEFAULT_AUTO_NOTIFY_SETTINGS.sendHourIst, 0, 23),
    lastRunAt: map.get('last_run_at') || null,
    lastRunSummary: map.get('last_run_summary') || null,
  };
}

async function saveSetting(env, key, value) {
  const now = nowIso();
  await run(
    env,
    'INSERT INTO auto_notification_settings (key, value, updated_at) VALUES (?, ?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at',
    [key, String(value), now]
  );
}

/**
 * Pure helper to determine KYC/Bank reminder message for a user.
 * Returns null if user has completed both KYC and Bank linking.
 */
export function buildKycBankReminderForUser(user) {
  const kycDone = user.kyc_completed === 1 || user.kyc_completed === true;
  const bankDone = user.bank_details_completed === 1 || user.bank_details_completed === true;
  if (kycDone && bankDone) return null;

  const firstName = String(user.name || 'Partner').trim().split(/\s+/)[0] || 'Partner';
  if (!kycDone && !bankDone) {
    return {
      category: 'kyc_bank_pending',
      title: 'Complete KYC & Bank Linking',
      body: `Hi ${firstName}, आपका KYC वेरिफिकेशन और बैंक अकाउंट लिंकिंग अभी लंबित है। कृपया ऐप में प्रोफ़ाइल खोलकर इसे पूरा करें ताकि पेआउट और सेवाएँ सक्रिय हो सकें।`,
      actionRoute: '/profile/kyc-bank',
    };
  }
  if (!kycDone) {
    return {
      category: 'kyc_pending',
      title: 'KYC Verification Pending',
      body: `Hi ${firstName}, आपका KYC वेरिफिकेशन अभी अपूर्ण है। कृपया अपने पैन/आधार विवरण अपलोड कर KYC प्रक्रिया पूर्ण करें।`,
      actionRoute: '/profile/kyc-bank',
    };
  }
  return {
    category: 'bank_pending',
    title: 'Link Your Bank Account',
    body: `Hi ${firstName}, आपने अभी तक अपना बैंक अकाउंट लिंक नहीं किया है। कमीशन और पेआउट प्राप्त करने हेतु कृपया बैंक विवरण जोड़ें।`,
    actionRoute: '/profile/kyc-bank',
  };
}

/**
 * Pure helper to build reminder for a banker who has not uploaded a bank policy yet.
 */
export function buildBankerPolicyReminderForUser(user) {
  const firstName = String(user.name || 'Banker').trim().split(/\s+/)[0] || 'Banker';
  const company = String(user.company || '').trim();
  const bankLabel = company ? ` (${company})` : '';
  return {
    category: 'banker_policy_pending',
    title: 'Upload Your Bank Policy',
    body: `Hi ${firstName}, आपने अभी तक अपने बैंक${bankLabel} की लोन पॉलिसी अपलोड नहीं की है। पॉलिसी अपलोड करें ताकि Dhankund CRM से सीधे योग्य लोन फ़ाइलें प्राप्त कर सकें।`,
    actionRoute: '/banker/upload-policy',
  };
}

/**
 * Pure filter identifying bankers who have not uploaded any policy.
 */
export function filterBankersWithoutPolicy(bankerUsers, policies) {
  const uploadedUids = new Set();
  const uploadedMobiles = new Set();
  const uploadedEmails = new Set();

  const cleanMobile = (m) => String(m || '').replace(/\D/g, '').slice(-10);

  for (const p of policies || []) {
    if (p.uploaded_by_uid) uploadedUids.add(String(p.uploaded_by_uid).trim());
    const m1 = cleanMobile(p.uploaded_by_mobile);
    const m2 = cleanMobile(p.banker_mobile);
    if (m1.length === 10) uploadedMobiles.add(m1);
    if (m2.length === 10) uploadedMobiles.add(m2);
    const em = String(p.banker_official_email || '').trim().toLowerCase();
    if (em) uploadedEmails.add(em);
  }

  return (bankerUsers || []).filter((u) => {
    const uid = String(u.id || '').trim();
    if (uid && uploadedUids.has(uid)) return false;
    const mob = cleanMobile(u.mobile);
    if (mob.length === 10 && uploadedMobiles.has(mob)) return false;
    const em = String(u.email || '').trim().toLowerCase();
    if (em && uploadedEmails.has(em)) return false;
    return true;
  });
}

async function getEligibleAudiences(env) {
  const [incompleteUsers, bankerUsers, policies] = await Promise.all([
    all(
      env,
      "SELECT id, name, email, mobile, role, company, fcm_token, kyc_completed, bank_details_completed FROM users WHERE lower(trim(coalesce(role, ''))) NOT IN ('admin', 'staff') AND coalesce(is_active, 1) = 1 AND (coalesce(kyc_completed, 0) = 0 OR coalesce(bank_details_completed, 0) = 0)"
    ),
    all(
      env,
      "SELECT id, name, email, mobile, role, company, fcm_token FROM users WHERE lower(trim(coalesce(role, ''))) LIKE '%banker%' AND coalesce(is_active, 1) = 1"
    ),
    all(
      env,
      'SELECT id, uploaded_by_uid, uploaded_by_mobile, banker_mobile, banker_official_email FROM bank_policies'
    ).catch(() => []),
  ]);

  const bankersMissingPolicy = filterBankersWithoutPolicy(bankerUsers, policies);
  return {
    incompleteKycBankUsers: incompleteUsers || [],
    bankersWithoutPolicy: bankersMissingPolicy,
  };
}

/**
 * Runs automatic reminders for incomplete KYC/Bank users and bankers without policies.
 * Called from Cloudflare Cron (`scheduled()`) and from CRM Admin "Run Now".
 */
export async function runAutomatedReminders(env, options = {}) {
  const force = options.force === true;
  const nowDate = options.now instanceof Date ? options.now : new Date();
  await ensureAutoNotificationSchema(env);

  const settings = await loadAutoNotifySettings(env);
  if (!force && !settings.enabled) {
    return { skipped: true, reason: 'disabled' };
  }

  // Respect IST daily window for automatic cron runs so users receive reminders at daytime
  if (!force) {
    const ist = new Date(nowDate.getTime() + 330 * 60 * 1000);
    const istHour = ist.getUTCHours();
    if (istHour < settings.sendHourIst || istHour > settings.sendHourIst + 1) {
      return { skipped: true, reason: 'outside_ist_window', istHour };
    }
  }

  const cutoffIso = new Date(nowDate.getTime() - settings.cooldownHours * 3600 * 1000).toISOString();
  const [{ incompleteKycBankUsers, bankersWithoutPolicy }, recentLogs, tokenRows] = await Promise.all([
    getEligibleAudiences(env),
    all(env, 'SELECT user_id, category, sent_at FROM auto_notification_log WHERE sent_at >= ? AND status = ?', [cutoffIso, 'sent']),
    all(env, 'SELECT user_id, token FROM fcm_tokens'),
  ]);

  const recentlySent = new Set(
    (recentLogs || []).map((r) => `${r.user_id}::${r.category}`)
  );

  const tokensByUser = new Map();
  for (const row of tokenRows || []) {
    if (!row.user_id || !row.token) continue;
    const uid = String(row.user_id);
    if (!tokensByUser.has(uid)) tokensByUser.set(uid, new Set());
    tokensByUser.get(uid).add(String(row.token));
  }

  const summary = {
    ranAt: nowDate.toISOString(),
    force,
    kycBankEligible: incompleteKycBankUsers.length,
    bankerPolicyEligible: bankersWithoutPolicy.length,
    inAppCreated: 0,
    pushSent: 0,
    pushFailed: 0,
    skippedCooldown: 0,
  };

  const dispatchList = [];
  if (settings.kycBankEnabled) {
    for (const u of incompleteKycBankUsers) {
      const rem = buildKycBankReminderForUser(u);
      if (rem) dispatchList.push({ user: u, reminder: rem });
    }
  }
  if (settings.bankerPolicyEnabled) {
    for (const u of bankersWithoutPolicy) {
      const rem = buildBankerPolicyReminderForUser(u);
      dispatchList.push({ user: u, reminder: rem });
    }
  }

  // Cap per cron tick to stay well inside Worker subrequest limits; remaining users
  // are automatically picked up on the next 5-minute cron tick within the 2-hour window.
  const maxBatch = force ? 150 : 40;
  let processed = 0;

  for (const item of dispatchList) {
    if (processed >= maxBatch) break;
    const uid = String(item.user.id);
    const { category, title, body, actionRoute } = item.reminder;
    const dedupKey = `${uid}::${category}`;

    if (!force && recentlySent.has(dedupKey)) {
      summary.skippedCooldown += 1;
      continue;
    }

    processed += 1;
    const nowStr = nowIso();
    const notifId = randomId();

    // 1. Store In-App Notification in D1
    await insertRow(env, 'user_notifications', {
      id: notifId,
      user_id: uid,
      category,
      title,
      body,
      action_route: actionRoute,
      is_read: 0,
      created_at: nowStr,
    });
    summary.inAppCreated += 1;

    // 2. Send FCM Push Notification to all registered device tokens (FCM ONLY)
    const userTokens = new Set(tokensByUser.get(uid) || []);
    if (item.user.fcm_token && String(item.user.fcm_token).trim()) {
      userTokens.add(String(item.user.fcm_token).trim());
    }

    let anyPushOk = false;
    let lastErr = null;
    for (const token of userTokens) {
      try {
        await sendFcm(env, {
          token,
          title,
          body,
          data: {
            category,
            action_route: actionRoute,
            notification_id: notifId,
          },
        });
        summary.pushSent += 1;
        anyPushOk = true;
      } catch (e) {
        summary.pushFailed += 1;
        lastErr = e && e.message ? e.message : String(e);
      }
    }

    await insertRow(env, 'auto_notification_log', {
      id: randomId(),
      user_id: uid,
      category,
      channel: anyPushOk ? 'fcm+in_app' : 'in_app',
      sent_at: nowStr,
      status: 'sent',
      error_message: lastErr ? lastErr.slice(0, 240) : null,
    });
    recentlySent.add(dedupKey);
  }

  await saveSetting(env, 'last_run_at', summary.ranAt);
  await saveSetting(env, 'last_run_summary', JSON.stringify(summary));
  return summary;
}

export function registerAutoNotificationRoutes(app, deps) {
  const { auth, requireAdmin, readJson } = deps;

  // Mobile App User Endpoints
  app.get('/api/v1/notifications', auth, async function (c) {
    await ensureAutoNotificationSchema(c.env);
    const me = c.get('user');
    const limit = Math.max(1, Math.min(100, Number(c.req.query('limit')) || 40));

    const [rows, unreadRow, userRow] = await Promise.all([
      all(c.env, 'SELECT * FROM user_notifications WHERE user_id = ? ORDER BY created_at DESC LIMIT ?', [me.sub, limit]),
      first(c.env, 'SELECT COUNT(*) AS cnt FROM user_notifications WHERE user_id = ? AND is_read = 0', [me.sub]),
      first(c.env, 'SELECT id, name, role, company, mobile, email, kyc_completed, bank_details_completed FROM users WHERE id = ?', [me.sub]),
    ]);

    // Also compute live pending action checklist so user always sees real-time status
    const pendingActions = [];
    if (userRow) {
      const kycBankRem = buildKycBankReminderForUser(userRow);
      if (kycBankRem) pendingActions.push(kycBankRem);

      const roleL = String(userRow.role || '').toLowerCase();
      if (roleL.includes('banker')) {
        const policies = await all(c.env, 'SELECT id, uploaded_by_uid, uploaded_by_mobile, banker_mobile, banker_official_email FROM bank_policies').catch(() => []);
        const missing = filterBankersWithoutPolicy([userRow], policies);
        if (missing.length > 0) {
          pendingActions.push(buildBankerPolicyReminderForUser(userRow));
        }
      }
    }

    return c.json({
      notifications: (rows || []).map((r) => ({
        id: r.id,
        category: r.category,
        title: r.title,
        body: r.body,
        actionRoute: r.action_route,
        isRead: r.is_read === 1,
        createdAt: r.created_at,
      })),
      unreadCount: Number(unreadRow && unreadRow.cnt) || 0,
      pendingActions,
    });
  });

  app.patch('/api/v1/notifications/:id/read', auth, async function (c) {
    await ensureAutoNotificationSchema(c.env);
    const me = c.get('user');
    const id = c.req.param('id');
    await run(c.env, 'UPDATE user_notifications SET is_read = 1 WHERE id = ? AND user_id = ?', [id, me.sub]);
    return c.json({ success: true });
  });

  app.post('/api/v1/notifications/read-all', auth, async function (c) {
    await ensureAutoNotificationSchema(c.env);
    const me = c.get('user');
    await run(c.env, 'UPDATE user_notifications SET is_read = 1 WHERE user_id = ? AND is_read = 0', [me.sub]);
    return c.json({ success: true });
  });

  // CRM Admin Control Endpoints
  app.get('/api/v1/admin/auto-notifications/status', requireAdmin, async function (c) {
    const [settings, audiences, recentLogs] = await Promise.all([
      loadAutoNotifySettings(c.env),
      getEligibleAudiences(c.env),
      all(c.env, 'SELECT category, channel, status, COUNT(*) AS cnt FROM auto_notification_log WHERE sent_at >= ? GROUP BY category, channel, status', [
        new Date(Date.now() - 7 * 24 * 3600 * 1000).toISOString(),
      ]),
    ]);

    return c.json({
      settings,
      eligibleCounts: {
        kycBankIncomplete: audiences.incompleteKycBankUsers.length,
        bankersWithoutPolicy: audiences.bankersWithoutPolicy.length,
      },
      last7DaysStats: recentLogs || [],
    });
  });

  app.put('/api/v1/admin/auto-notifications/settings', requireAdmin, async function (c) {
    await ensureAutoNotificationSchema(c.env);
    const b = await readJson(c);
    if (b.enabled !== undefined) await saveSetting(c.env, 'enabled', b.enabled ? 'true' : 'false');
    if (b.kycBankEnabled !== undefined) await saveSetting(c.env, 'kyc_bank_enabled', b.kycBankEnabled ? 'true' : 'false');
    if (b.bankerPolicyEnabled !== undefined) await saveSetting(c.env, 'banker_policy_enabled', b.bankerPolicyEnabled ? 'true' : 'false');
    if (b.cooldownHours !== undefined) {
      const hrs = Math.max(1, Math.min(168, parseInt(b.cooldownHours, 10) || 24));
      await saveSetting(c.env, 'cooldown_hours', String(hrs));
    }
    if (b.sendHourIst !== undefined) {
      const hr = Math.max(0, Math.min(23, parseInt(b.sendHourIst, 10) || 10));
      await saveSetting(c.env, 'send_hour_ist', String(hr));
    }
    const updated = await loadAutoNotifySettings(c.env);
    return c.json({ success: true, settings: updated });
  });

  app.post('/api/v1/admin/auto-notifications/run-now', requireAdmin, async function (c) {
    const result = await runAutomatedReminders(c.env, { force: true });
    return c.json({ success: true, summary: result });
  });
}
