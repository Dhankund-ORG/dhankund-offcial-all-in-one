# Architecture decisions

Short records of the decisions that shape the repository. When a decision changes, update this file and the matching rule file.

## D1 — Cloudflare Workers with Assets, never Pages

**Decision:** every deployable (API, CRM, DSA Web, official site) is a Cloudflare Worker. Frontends use Workers Assets via `[assets] directory = "..."` in `wrangler.toml`.

**Why:** one deployment model, one account, one set of bindings (D1, R2, Email, Durable Objects) reachable from the same Worker. Pages would split hosting, duplicate config, and cannot bind the same resources cleanly.

**Consequences:** no `wrangler pages deploy`, no `pages_build_output_dir`, no Pages build settings. The Next.js adapter name (`@opennextjs/cloudflare`) is only a build tool; the target is still Workers.

## D2 — One shared D1 database

**Decision:** a single database `dhankund-crm`, binding `DB`, shared by every product.

**Why:** users, loans, referrals, blog, and CRM records are the same business data. One database avoids cross-database sync and keeps joins possible.

**Consequences:** any schema change can affect all four products. Migrations must be additive and tested (`test/production_hardening.test.js`, `test/referral.test.js`, `test/mpin_sync.test.js`). `schema.sql` and the runtime `ensure*Schema()` functions must stay in sync.

## D3 — One shared R2 bucket

**Decision:** `dhankund-storage`, binding `R2_BUCKET`, for all files.

**Why:** one bucket, one access path through the API, no per-app credentials.

**Consequences:** clients never hold R2 keys; uploads/downloads go through `/api/v1/upload` and `/api/v1/download/:filename`.

## D4 — Firebase only for FCM

**Decision:** the only Firebase service allowed is Cloud Messaging. No Firebase Auth, Firestore, Realtime Database, Storage, Hosting, Analytics, Crashlytics, Remote Config, App Distribution, or Cloud Functions.

**Why:** D1 is the database and the API owns auth. FCM is the one thing Cloudflare does not provide natively.

**Consequences:** no `firebase.json`, `.firebaserc`, or `firestore.rules`. FCM uses the HTTP v1 API with a service account (`FIREBASE_SERVICE_ACCOUNT`). `google-services.json` / `GoogleService-Info.plist` are client config and may be committed; the service-account JSON never is.

## D5 — Deploy only through GitHub Actions

**Decision:** production is deployed by workflows on `master`. Local commands are for inspection, tests, and builds.

**Why:** reproducible deploys, secrets stay in GitHub, no laptop-to-production drift.

**Consequences:** `deploy_api.yml` injects the D1 id, applies `schema.sql`, ensures the R2 bucket, deploys, sets Worker secrets, and smoke-tests `/api/health`.

## D6 — Feature branches and pull requests

**Decision:** never commit directly to `master`. Every change goes through a branch, a PR, and green CI.

**Why:** reviewable history, CI gate, easy rollback by revert.

**Consequences:** merge only when all checks pass. Read logs on failure and fix on the branch.

## D7 — `config.env` for app configuration

**Decision:** Flutter apps read `API_BASE_URL` from `config.env`, written by CI. When empty, both apps fall back to `https://api.dhankund.com`.

**Why:** the API host is not a secret and the fallback keeps web builds working even if the file is missing.

**Consequences:** `config.env` is generated, not committed.

## D8 — DSA app keeps its Android id

**Decision:** the DSA app keeps application id `com.dhankund.banker` and Flutter package `my_flutter_app`.

**Why:** changing the application id would break the Play Store listing and existing installs.

**Consequences:** the folder name and package name look different; that is expected. Do not rename them without a migration plan.

## D9 — WhatsApp broadcast uses a Durable Object

**Decision:** the broadcast sender is a Durable Object (`WhatsappBroadcastSender`) plus a 5-minute cron.

**Why:** sending to a large audience takes longer than one request; the Durable Object keeps state and the cron resumes an interrupted campaign.

**Consequences:** the root `wrangler.toml` needs the DO binding and migration tag. Details in `docs/WHATSAPP_MODULE.md`.

## D10 — Site blog is server-rendered in the Worker

**Decision:** `dhankund_official_site/worker.js` renders `/blog`, `/blog/:slug`, `/sitemap.xml`, and `/robots.txt` itself, reading from the shared API.

**Why:** SEO-friendly HTML without an extra runtime, and the blog data already lives in D1.

**Consequences:** the site Worker must keep working with the API's blog contract. Pages-style `functions/api/*` handlers are not used and must not be added back.

## D11 — R2 files are public only by prefix

**Decision:** `worker/files.js` classifies every key. Public prefixes (blog, banners, bank policies, profile pictures, status media, legacy `one_pager_*`) are served without a session. Everything else is private and needs a Bearer token or a 10-minute signed URL from `POST /api/v1/files/sign`.

**Why:** KYC papers and loan documents were stored under guessable names and served by an unauthenticated download route. A public URL is fine for a banner and unacceptable for an Aadhaar card.

**Consequences:** new uploads carry `customMetadata.owner` and `visibility`; private downloads are owner-checked (admins/staff may read all). Legacy objects have no owner metadata, so only admin/staff can read them. Unsafe keys, active content types and files over 25 MB are rejected. The CRM signs private document URLs before previewing them.

## D12 — Merge gate: all checks and reviews

**Decision:** a pull request may be merged only when every CI check is `success` and every AI/automated review comment is resolved. Pending, skipped, neutral or failed checks block the merge.

**Why:** a partially green run can hide a broken build or a security regression, and an automated review often catches what tests do not.

**Consequences:** wait for the full run, fix valid review comments on the branch, and re-run. Never dismiss a review just to merge. This gate is permanent and applies to agents and humans alike.

## D13 — The site builds with OpenNext on Next.js 16.4.x

**Decision:** the official site builds with `@opennextjs/cloudflare` (1.20.19) and pins Next.js 16.4.6. `@cloudflare/next-on-pages` is retired.

**Why:** next-on-pages 1.13.16 supports Next.js `<=15.5.2` only, and the Next 15 line accumulated critical RCE advisories in the Image Optimization API (AVIF/SVG and Windows-hosted servers). OpenNext 1.20.19 supports Next.js `>=16.4.5`, so moving to 16.4.6 closes those advisories instead of waiting for backports. 16.5.0 is deliberately avoided for now: it emits `functions-config-manifest.json`, which OpenNext 1.20.19 loads with an unsupported dynamic require and every Next route returns 500. The version is pinned exactly (no `^`) so an `npm install` cannot silently pull 16.5.x back in; raise the pin only after OpenNext supports the manifest. The site keeps `images.unoptimized = true`, so the affected optimizer is not exposed, and the upgrade removes the dependency risk anyway.

**Consequences:** `npm run build:cloudflare` emits `.open-next/worker.js` + `.open-next/assets`; `wrangler.toml` points `[assets]` there and the custom `worker.js` imports the generated worker. The compatibility date moved to 2024-09-23 with `nodejs_compat` (OpenNext's minimum). CI now runs the OpenNext build and `wrangler deploy --dry-run`, so the adapter is verified on every PR. Next 16 builds with Turbopack by default, and OpenNext 1.20.19 patches the Turbopack runtime for Workers. `eslint-config-next` 16 ships native ESLint 9 flat config, so `eslint.config.mjs` imports `core-web-vitals` and `typescript` directly instead of using `FlatCompat`. `tsconfig.json` uses `jsx: react-jsx`, which Next 16 sets automatically. Two dev-only transitive packages are held at patched versions with `overrides` (`ws` 8.23.1 for miniflare, `terser` 5.51.4 for OpenNext's minifier), so `npm audit` reports 0 vulnerabilities without downgrading wrangler or OpenNext.

## D14 — Outbound email uses Resend, not the Cloudflare `send_email` binding

**Decision:** the shared API sends email through the Resend HTTP API (`worker/email.js`, `sendEmail()`) with a `RESEND_API_KEY` secret. The Cloudflare `send_email` binding is not configured on the free plan.

**Why:** Cloudflare Email Sending works on the Workers Free plan only for verified destination addresses in the same account. Password-reset OTPs and broadcasts go to arbitrary user addresses, which needs the Workers Paid plan. Resend's free tier covers these sends with a plain `fetch()` and no paid Workers plan. Keeping a `SEB` binding fallback means an account that later upgrades still works.

**Consequences:** `RESEND_API_KEY` must be set in GitHub Secrets and is injected by `deploy_api.yml`. Without it, email-only routes return a clear `503`; contact leads are still saved and push/WhatsApp still work. The sender domain must be verified in Resend, and `EMAIL_FROM` can override the default sender. The official site no longer sends its own email; the shared API owns the contact notification, which also removes the duplicate mail the old setup produced.
