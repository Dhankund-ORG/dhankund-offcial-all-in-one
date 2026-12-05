// Outbound email.
//
// Cloudflare's `send_email` binding only delivers to arbitrary recipients on
// the Workers Paid plan, so the shared API sends through Resend's HTTP API
// instead. Resend works on the Workers Free plan with a plain `fetch()` and a
// `RESEND_API_KEY` secret.
//
// A `SEB` binding is still honoured when it is present so an account that
// already has Cloudflare Email Sending configured keeps working. Callers should
// use `isEmailConfigured()` before doing work that only exists to send mail.

const RESEND_ENDPOINT = 'https://api.resend.com/emails';
const DEFAULT_FROM = 'Dhankund <noreply@dhankund.com>';

export class EmailNotConfiguredError extends Error {
  constructor() {
    super('Email is not configured. Set the RESEND_API_KEY secret on the Worker.');
    this.name = 'EmailNotConfiguredError';
    this.code = 'EMAIL_NOT_CONFIGURED';
  }
}

export function isEmailConfigured(env) {
  if (env && typeof env.RESEND_API_KEY === 'string' && env.RESEND_API_KEY.trim()) return true;
  return !!(env && env.SEB && typeof env.SEB.send === 'function');
}

export async function sendEmail(env, message) {
  const apiKey = env && typeof env.RESEND_API_KEY === 'string' ? env.RESEND_API_KEY.trim() : '';
  if (apiKey) return sendWithResend(apiKey, env, message);
  if (env && env.SEB && typeof env.SEB.send === 'function') return env.SEB.send(message);
  throw new EmailNotConfiguredError();
}

async function sendWithResend(apiKey, env, message) {
  const payload = {
    from: message.from || (env && env.EMAIL_FROM) || DEFAULT_FROM,
    to: Array.isArray(message.to) ? message.to : [message.to],
    subject: message.subject,
  };
  if (message.html) payload.html = message.html;
  if (message.text) payload.text = message.text;
  if (message.replyTo) payload.reply_to = message.replyTo;
  if (message.cc) payload.cc = Array.isArray(message.cc) ? message.cc : [message.cc];
  if (message.bcc) payload.bcc = Array.isArray(message.bcc) ? message.bcc : [message.bcc];

  const response = await fetch(RESEND_ENDPOINT, {
    method: 'POST',
    headers: {
      Authorization: 'Bearer ' + apiKey,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(payload),
  });

  let data = {};
  try { data = await response.json(); } catch (_) {}
  if (!response.ok) {
    const detail = (data && (data.message || data.error)) || ('HTTP ' + response.status);
    const error = new Error('Resend error: ' + detail);
    error.code = (data && data.name) || ('RESEND_' + response.status);
    error.status = response.status;
    throw error;
  }
  return data;
}
