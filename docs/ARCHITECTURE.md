# Architecture

Dhankund is one monorepo that ships four products on a single Cloudflare account, one D1 database, one R2 bucket, and one API.

## 1. System overview

```
                    ┌──────────────────────────────────────────┐
   www.dhankund.com │  dhankund_official_site  (Next.js 16)     │
   dhankund.com ──► │  Worker + Assets, blog SSR in worker.js   │
                    └───────────────┬──────────────────────────┘
                                    │  fetch
   crm.dhankund.com ┌───────────────▼──────────────────────────┐
                    │  dhankund_crm  (Flutter Web)              │
                    │  Worker + Assets (build/web)              │
                    └───────────────┬──────────────────────────┘
                                    │  fetch
   dsa.dhankund.com ┌───────────────▼──────────────────────────┐
   Play Store app   │  DSA-Banker-flutter app                   │
                    │  Flutter Web / Android / iOS              │
                    └───────────────┬──────────────────────────┘
                                    │  HTTPS + Bearer JWT
                    ┌───────────────▼──────────────────────────┐
                    │  Shared API Worker  api.dhankund.com      │
                    │  Hono.js: worker.js + worker/*.js         │
                    └───┬──────────┬──────────┬─────────┬───────┘
                        │          │          │         │
                    ┌───▼───┐  ┌───▼───┐  ┌───▼────┐ ┌──▼──────────┐
                    │  D1   │  │  R2   │  │ Resend │ │ Durable Obj │
                    │dhankund│  │dhankund│ │ HTTP   │ │ WhatsApp    │
                    │  -crm │  │-storage│ │ API    │ │ broadcast   │
                    └───────┘  └───────┘  └────────┘ └─────────────┘
                                                          │
                                            FCM HTTP v1 ──┘ (push)
```

## 2. Domains

| Domain | Project | Hosting |
| --- | --- | --- |
| `api.dhankund.com` | `worker.js` + `worker/` | Cloudflare Worker (`custom_domain`) |
| `crm.dhankund.com` | `dhankund_crm/` | Worker with Assets |
| `dsa.dhankund.com` | `DSA-Banker-flutter app/` | Worker with Assets |
| `www.dhankund.com` | `dhankund_official_site/` | Worker with Assets |
| `dhankund.com` | `apex_redirect_worker.js` | Worker → 301 to `www` |

No `*.pages.dev` host exists, and Cloudflare Pages must never be introduced.

## 3. Request flow

1. A Flutter or Next.js client calls `https://api.dhankund.com/api/v1/...`.
2. `worker.js` matches the route, applies CORS (`worker/cors.js`) and security middleware, then calls the route handler.
3. Handlers use `worker/db.js` (`all`, `first`, `insertRow`, `updateRow`, `deleteRow`) against the `DB` D1 binding.
4. File uploads/downloads use the R2 helpers in `worker/files.js` with the `R2_BUCKET` binding.
5. Email goes through `sendEmail()` in `worker/email.js` (Resend HTTP API, `RESEND_API_KEY`).
6. Auth uses an HS256 JWT signed with `SESSION_SECRET`; clients send `Authorization: Bearer <token>`.
7. Admin-only routes use `requireAdmin` (49 uses) which verifies the JWT and the user's role in D1.

## 4. API surface

Routes are registered in `worker.js`; the OpenAPI description lives in `worker/openapi.js` and is served at `/api/openapi.json` (HTML at `/docs`).

| Group | Examples |
| --- | --- |
| Health / discovery | `GET /api/health`, `GET /api`, `GET /api/openapi.json`, `GET /docs` |
| Auth | `POST /api/v1/auth/signup`, `login`, `logout`, `refresh`, `forgot-password`, `verify-otp`, `reset-password`, `verify-password`, `GET /api/v1/auth/me` |
| Profile | `GET/PUT /api/v1/me/profile`, MPIN (`/me/mpin`), KYC, bank, loans, referrals |
| Business intake | `POST /api/v1/registrations`, `/loans`, `/referrals`, `/insurance-applications` |
| Social | statuses, news-feed, likes, comments |
| B2B / banker | shared files, banker matching, policy upload |
| Blog | public `GET /api/v1/blog`, `/:slug`, categories; admin CRUD; OTP login for the Blog Studio |
| Banners / policies | `GET /api/v1/banners`, `/bank-policies`, admin CRUD |
| Files | `POST /api/v1/upload`, `GET /api/v1/download/:filename` |
| CRM admin | overview, registrations, kyc-bank-users, users, leads, broadcasts |
| Push | `POST /api/v1/devices`, `POST /api/v1/push`, broadcast push |
| WhatsApp | webhook, inbox, templates, broadcast (see `docs/WHATSAPP_MODULE.md`) |

Total: about 132 route registrations.

### KYC and bank details

`POST /api/v1/me/kyc` only stores the PAN, Aadhaar and uploaded document. Nothing is checked against UIDAI or a credit bureau, so the route does **not** set `kyc_completed`; the DSA app shows the submission as "In review". An admin verifies the document in the CRM, which calls `PATCH /api/v1/users/:uid/kyc`. If an already-verified user changes any of the three values, `kyc_completed` is cleared and the admin has to verify the new identity again. Payouts stay locked until both KYC and bank details are in place. Bank details (`POST /api/v1/me/bank`) are self-declared data entry, not a verification step.

## 5. D1 schema (32 tables)

`users`, `registrations`, `loan_applications`, `referrals`, `admin_posts`, `news_feed`, `blog_categories`, `blog_posts`, `statuses`, `bank_policies`, `banker_shared_files`, `broadcast_history`, `fcm_tokens`, `banners`, `password_reset_otps`, `otp_rate_limits`, `blocked_ips`, `ip_security_logs`, `blog_admin_otps`, `insurance_applications`, `wa_contacts`, `wa_messages`, `wa_templates`, `wa_broadcasts`, `wa_broadcast_recipients`, `wa_webhook_events`, `wa_settings`, `wa_alerts`, `daily_leads`, `crm_chat_rooms`, `crm_chat_members`, `crm_chat_messages`.

- Schema source of truth: `schema.sql`.
- Runtime migrations: the `ensure*Schema()` functions in `worker.js` create/alter tables at startup so a deploy never breaks on a missing column.
- A schema change needs both: the `schema.sql` edit **and** the matching `ensure*Schema()` edit, plus a test (see `test/production_hardening.test.js`, `test/referral.test.js` and `test/mpin_sync.test.js` for schema-parity examples).

## 6. R2 storage

- Bucket: `dhankund-storage`, binding `R2_BUCKET`.
- Used for KYC documents, bank policies, banners, blog images, and shared files.
- Public URLs are served through `GET /api/v1/download/:filename`; uploads go through `POST /api/v1/upload`.
- The Flutter clients call `CloudflareR2Service`, which talks to those API routes. They never hold R2 credentials.

### File access model

`worker/files.js` owns the key policy.

| Prefix | Visibility |
| --- | --- |
| `blog/`, `banners/`, `bank_policies/`, `admin_posts_images/`, `news_feed_images/`, `profile_pictures/`, `status_media/`, `one_pager_*` | public (no session needed) |
| everything else (`kyc_documents/`, `bank_proofs/`, `banker_ids/`, `dsa_gumasta/`, `referrals/documents/`, bare loan file names) | private |

- Uploads record `customMetadata.owner` (the session user) and `visibility`.
- A private download needs either `Authorization: Bearer <token>` or a short-lived signed URL from `POST /api/v1/files/sign` (`?exp=&sig=`, 10 minutes).
- When a lead file is forwarded to a banker (`POST /api/v1/crm/share-file-banker`), a private `document_url` is re-signed for 30 days so the banker can open it. An object the sharer cannot read is dropped instead of shared.
- Owner metadata is enforced for new uploads. Legacy objects without owner metadata are admin/staff-only, because ownership cannot be proven.
- Unsafe keys (`..`, control characters, backslashes) and active content types (`text/html`, `image/svg+xml`, JavaScript) are rejected.
- Uploads are capped at 25 MB.

## 7. Email

- Provider: Resend HTTP API through `worker/email.js` (`sendEmail`, `isEmailConfigured`).
- Secret: `RESEND_API_KEY` (optional). When it is absent, email-only routes return a clear `503` instead of crashing. `EMAIL_FROM` overrides the default sender `Dhankund <noreply@dhankund.com>`.
- Why: Cloudflare's `send_email` binding only delivers to arbitrary recipients on the Workers Paid plan. Resend works on the Workers Free plan with a plain `fetch()`.
- Compatibility: if a `SEB` `send_email` binding is present it is still used as a fallback, so an account with Cloudflare Email Sending keeps working.
- Sender: a verified address on `dhankund.com` (or a Resend test sender while testing).
- Used for contact form delivery, password-reset OTP, blog-admin OTP, and admin notifications.
- **CRM broadcast** (`POST /api/v1/broadcasts`, admin): resolves the selected audiences to users, emails their unique addresses through `sendEmail()` with `{{name}}` personalisation, and records `email_sent`, `email_failed`, `email_skipped` and `push_sent` in `broadcast_history`. One request sends at most 100 emails (`BROADCAST_EMAIL_CAP`); the response reports how many were left for a follow-up batch. WhatsApp campaigns are **not** sent from this route; they use the WhatsApp module below.
- **Official site**: `/api/contact` forwards the lead to the shared API (`/api/v1/contact-lead`), which owns the notification email. The site Worker has no email provider of its own.

## 8. WhatsApp module

- Code: `worker/whatsapp*.js`.
- Tables: the eight `wa_*` tables.
- Broadcast sender: Durable Object `WhatsappBroadcastSender` (binding `WHATSAPP_SENDER`, migration tag `v1-whatsapp-sender`).
- Cron: `*/5 * * * *` restarts a broadcast that stopped halfway.
- Details: `docs/WHATSAPP_MODULE.md`.

## 9. Push notifications (FCM only)

- Server: `worker/fcm.js` calls the FCM HTTP v1 API with `FIREBASE_SERVICE_ACCOUNT`.
- Tokens: `fcm_tokens` table.
- Registration: `POST /api/v1/devices`.
- Sending: `POST /api/v1/push` (single) and the broadcast route (tokens filtered by the selected audiences).
- Client: the Flutter apps do not yet include `firebase_core` / `firebase_messaging`; this is the next planned change. Until then no device token is registered.
- Missing FCM secrets must never break any other route.

## 10. Deploy pipeline

Every production deploy is a GitHub Actions run triggered by a push to `master`:

| Workflow | Target |
| --- | --- |
| `deploy_api.yml` | tests → D1 schema → R2 bucket → `wrangler deploy` → secrets → health check |
| `crm_flutter_web_deploy.yml` | `flutter build web` → `wrangler deploy` |
| `dsa_flutter_web_deploy.yml` | `flutter build web` → `wrangler deploy` |
| `official_site_deploy.yml` | `build:cloudflare` → `wrangler deploy` (site + apex) |
| `crm_android_apk_build.yml`, `dsa_android_apk_build.yml` | release APK artifacts |
| `dsa_android_aab_build.yml`, `dsa_android_internal_build.yml` | Play Store / internal AAB |
| `crm_ios_build.yml`, `dsa_ios_build.yml` | unsigned iOS builds |

CI (`ci_*.yml`) runs on every pull request and must be green before merge.
