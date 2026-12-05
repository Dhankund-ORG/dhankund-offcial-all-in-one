import test from 'node:test';
import assert from 'node:assert/strict';
import { sendEmail, isEmailConfigured, EmailNotConfiguredError } from '../worker/email.js';

test('email is not configured without a key or a binding', () => {
  assert.equal(isEmailConfigured({}), false);
  assert.equal(isEmailConfigured({ RESEND_API_KEY: '   ' }), false);
  assert.equal(isEmailConfigured({ SEB: {} }), false);
});

test('sendEmail refuses to run when nothing is configured', async () => {
  await assert.rejects(
    () => sendEmail({}, { to: 'user@example.com', subject: 'Hi', text: 'Hi' }),
    EmailNotConfiguredError
  );
});

test('sendEmail posts the expected payload to Resend', async () => {
  const originalFetch = globalThis.fetch;
  let captured = null;
  globalThis.fetch = async (url, init) => {
    captured = { url, init };
    return new Response(JSON.stringify({ id: 'mail_1' }), {
      status: 200,
      headers: { 'content-type': 'application/json' },
    });
  };
  try {
    const result = await sendEmail({ RESEND_API_KEY: 're_test' }, {
      to: 'user@example.com',
      from: 'Dhankund <noreply@dhankund.com>',
      replyTo: 'info@dhankund.com',
      subject: 'Hi',
      html: '<p>Hi</p>',
      text: 'Hi',
    });
    assert.equal(result.id, 'mail_1');
    assert.equal(captured.url, 'https://api.resend.com/emails');
    assert.equal(captured.init.method, 'POST');
    assert.equal(captured.init.headers.Authorization, 'Bearer re_test');
    assert.equal(captured.init.headers['Content-Type'], 'application/json');
    const body = JSON.parse(captured.init.body);
    assert.deepEqual(body.to, ['user@example.com']);
    assert.equal(body.from, 'Dhankund <noreply@dhankund.com>');
    assert.equal(body.reply_to, 'info@dhankund.com');
    assert.equal(body.subject, 'Hi');
    assert.equal(body.html, '<p>Hi</p>');
    assert.equal(body.text, 'Hi');
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('sendEmail uses EMAIL_FROM when the caller omits a sender', async () => {
  const originalFetch = globalThis.fetch;
  let body = null;
  globalThis.fetch = async (_url, init) => {
    body = JSON.parse(init.body);
    return new Response('{"id":"mail_2"}', { status: 200 });
  };
  try {
    await sendEmail({ RESEND_API_KEY: 're_test', EMAIL_FROM: 'Dhankund <hello@dhankund.com>' }, {
      to: 'user@example.com', subject: 'Hi', text: 'Hi',
    });
    assert.equal(body.from, 'Dhankund <hello@dhankund.com>');
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('sendEmail surfaces a Resend failure with the provider message', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => new Response(
    JSON.stringify({ name: 'validation_error', message: 'domain is not verified' }),
    { status: 403 }
  );
  try {
    await assert.rejects(
      () => sendEmail({ RESEND_API_KEY: 're_test' }, { to: 'x@y.com', subject: 's', text: 't' }),
      /domain is not verified/
    );
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('a SEB binding is still supported as a fallback', async () => {
  let sent = null;
  const env = { SEB: { send: async (message) => { sent = message; return { id: 'seb' }; } } };
  assert.equal(isEmailConfigured(env), true);
  const result = await sendEmail(env, { to: 'a@b.com', subject: 's', text: 't' });
  assert.equal(result.id, 'seb');
  assert.equal(sent.to, 'a@b.com');
});
