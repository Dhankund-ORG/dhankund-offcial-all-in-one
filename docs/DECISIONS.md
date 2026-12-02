# Architecture decisions

Short records of the decisions that shape the repository. When a decision changes, update this file and the matching rule file.

## D1 — Cloudflare Workers with Assets, never Pages

**Decision:** every deployable (API, CRM, DSA Web, official site) is a Cloudflare Worker. Frontends use Workers Assets via `[assets] directory = "..."` in `wrangler.toml`.

**Why:** one deployment model, one account, one set of bindings (D1, R2, Email, Durable Objects) reachable from the same Worker. Pages would split hosting, duplicate config, and cannot bind the same resources cleanly.

**Consequences:** no `wrangler pages deploy`, no `pages_build_output_dir`, no Pages build settings. The Next.js adapter name (`@cloudflare/next-on-pages`) is only a build tool; the target is still Workers.

## D2 — One shared D1 database

**Decision:** a single database `dhankund-crm`, binding `DB`, shared by every product.

**Why:** users, loans, referrals, blog, and CRM records are the same business data. One database avoids cross-database sync and keeps joins possible.

**Consequences:** any schema change can affect all four products. Migrations must be additive and tested (`test/migration.test.js`). `schema.sql` and the runtime `ensure*Schema()` functions must stay in sync.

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
