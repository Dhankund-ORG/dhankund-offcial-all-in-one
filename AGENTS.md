# Dhankund monorepo — agent guide

This is the entry point for every AI agent working in this repository. Read this file first, then the rule file for the project you are about to touch.

## 1. What is in this repo

| Path | What it is | Production |
| --- | --- | --- |
| `/` (root) | Shared Hono.js API Worker: `worker.js` + `worker/` + `schema.sql` | `api.dhankund.com` |
| `dhankund_crm/` | Flutter Web admin CRM | `crm.dhankund.com` |
| `DSA-Banker-flutter app/` | Flutter mobile app for DSA / Banker / Partner / Customer | `dsa.dhankund.com` + Play Store (`com.dhankund.banker`) |
| `dhankund_official_site/` | Next.js 16 marketing site + blog | `www.dhankund.com` (`dhankund.com` 301 → www) |
| `test/` | Node unit tests for the shared API | runs in CI |
| `.github/workflows/` | CI + production deploy workflows | GitHub Actions |
| `docs/` | Architecture, secrets, testing, runbook, decisions, WhatsApp | reference |

All four projects share one Cloudflare account, one D1 database (`dhankund-crm`), one R2 bucket (`dhankund-storage`), and one API.

## 2. Non-negotiable stack

- **Cloudflare Workers with Assets only.** Never Cloudflare Pages, never `wrangler pages deploy`, never `pages_build_output_dir`.
- **D1** for all relational data. No Firestore, no Firebase database.
- **R2** for all files. No S3.
- **Resend** HTTP API for transactional email via the `RESEND_API_KEY` secret. The Cloudflare `send_email` binding is optional and only sends to arbitrary recipients on the Workers Paid plan.
- **Durable Objects** for long-running/instant work (WhatsApp broadcast sender).
- **Firebase only for FCM push.** No Firebase Auth, Firestore, Storage, Hosting, Analytics, Crashlytics.
- **Deploy only through GitHub Actions.** Local commands are for inspection, tests and builds.

## 3. Rule files (read before editing)

| Scope | File |
| --- | --- |
| Whole repo | `.agents/rules/ai-instructions.md` |
| CRM | `dhankund_crm/.agents/rules/dhankund-crm.md` |
| DSA app | `DSA-Banker-flutter app/.agents/rules/dhankund-dsa.md` |
| Official site | `dhankund_official_site/.agents/rules/dhankund-site.md` |

If a rule file and this guide ever disagree, the rule file wins and this guide must be fixed.

## 3b. Playbooks (skills)

Step-by-step procedures for recurring work live in `.agents/skills/<name>/SKILL.md`:

| Playbook | Use it for |
| --- | --- |
| `deploy` | shipping a merged change, checking deploys, rollback |
| `add-api-route` | a new route on the shared API, with docs and a test |
| `db-migration` | any D1 table/column change across all products |
| `flutter-screen` | CRM / DSA screen work and API wiring |
| `release-apk` | Android APK/AAB and iOS release builds |
| `debug-ci` | a red GitHub Actions run |

## 4. Commands

### Shared API (repo root)

```bash
npm install
npm test                 # node --test (test/*.test.js)
npm run dev              # wrangler dev
npm run deploy           # wrangler deploy (do not run for production; CI does it)
```

### CRM (`dhankund_crm/`)

```bash
flutter pub get
flutter analyze
flutter test
flutter build web --release
```

### DSA app (`DSA-Banker-flutter app/`)

```bash
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
```

### Official site (`dhankund_official_site/`)

```bash
npm install
npm run dev
npm run build
npm run build:cloudflare   # OpenNext Worker output for Workers
npm run lint
```

Flutter is not installed in the default local environment. If you cannot run Flutter locally, rely on the `ci_crm` / `ci_dsa` workflows and read their logs.

## 5. Where to change what

| Change | Files |
| --- | --- |
| API route | `worker.js` (register) + `worker/*.js` (logic) + `worker/openapi.js` (docs) + a test in `test/` |
| Database table/column | `schema.sql` + the matching `ensure*Schema()` in `worker.js` + a migration test |
| WhatsApp behaviour | `worker/whatsapp*.js` + `docs/WHATSAPP_MODULE.md` + `test/whatsapp.test.js` |
| R2 file access (public vs private) | `worker/files.js` + `test/files.test.js` + `docs/ARCHITECTURE.md` |
| CRM screen | `dhankund_crm/lib/screens/pages/*.dart` + `lib/api_service.dart` for API calls |
| DSA screen | `DSA-Banker-flutter app/lib/presentation/**` + `lib/services/api_service.dart` |
| Site page | `dhankund_official_site/src/app/**` |
| Site Worker routes (blog, sitemap, contact) | `dhankund_official_site/worker.js` |
| Deploy / CI | `.github/workflows/*.yml` |
| Shared config | `wrangler.toml`, `dhankund_crm/wrangler.toml`, `DSA-Banker-flutter app/wrangler.toml`, `dhankund_official_site/wrangler.toml` |

## 6. Definition of done

- [ ] Work is on a feature branch, never on `master`.
- [ ] `npm test` passes for API changes; `flutter analyze` passes for Flutter changes; `npm run build` passes for site changes.
- [ ] New behaviour has a test (API) or a manual test note (UI).
- [ ] No secret, service-account JSON, keystore or `.env` is committed.
- [ ] No Cloudflare Pages / Firestore reference is introduced.
- [ ] `docs/` updated if behaviour, secrets or deployment changed.
- [ ] PR opened and **every** check finished green — tests, builds, deploys and any AI/automated review. Never merge on a partial green or with an open review comment.
- [ ] After merge, check the deploy workflows and the live domains.

## 7. Known gaps (as of December 2026)

- FCM is wired on the server (`/api/v1/devices` now requires a Bearer token), but the Flutter apps do not yet include `firebase_core` / `firebase_messaging`, so no device token is registered. Push work is planned separately.
- Private R2 files (KYC, loans, banker IDs) now need a Bearer token or a signed URL; public prefixes (blog, banners, bank policies, profile pictures, status media) stay open. Legacy objects without owner metadata are readable by admin/staff only.
- `dhankund_crm` and the DSA app have no local Flutter SDK in this environment; use CI for build verification.
- There are no preview environments. Every deploy targets production.
- The site's `functions/api/*` Pages-style handlers were removed; the Worker entry (`worker.js`) handles `/api/contact`, and all other business APIs live on `api.dhankund.com`.
- The site runs Next.js 16 (pinned 16.4.6, Turbopack build) with `@opennextjs/cloudflare`. The old `@cloudflare/next-on-pages` adapter only supports Next.js `<=15.5.2`, so it was retired; the site now builds `.open-next/worker.js` + `.open-next/assets`. `eslint-config-next` 16 ships native flat config, so `eslint.config.mjs` no longer uses `FlatCompat`.
