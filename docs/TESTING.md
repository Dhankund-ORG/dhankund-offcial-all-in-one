# Testing and builds

Every project has a CI workflow. A pull request must be green before merge, and the `master` deploy runs the same checks again.

## Shared API (repo root)

```bash
npm install
npm test              # node --test, runs test/*.test.js
```

Test suites:

| File | Covers |
| --- | --- |
| `test/auth_stability.test.js` | login, refresh, token handling |
| `test/security.test.js` | auth guards, input hardening |
| `test/files.test.js` | R2 public/private keys, signed URLs, upload limits |
| `test/production_hardening.test.js` | headers, CORS, rate limits |
| `test/migration.test.js` | schema + `ensure*Schema()` parity |
| `test/bank_policy.test.js` | bank policy routes |
| `test/blog.test.js` | blog public + admin routes |
| `test/referral.test.js` | referral flow |
| `test/mpin_sync.test.js` | MPIN set/verify/sync |
| `test/whatsapp.test.js` | WhatsApp webhook + broadcast |

Rules:

- A new route needs a test in the matching file (or a new file).
- A schema change needs a test in `migration.test.js`.
- Tests run against the in-repo Worker with a mocked/embedded D1, so they must not call production.

Local dev server (optional):

```bash
npm run dev           # wrangler dev
```

## CRM (`dhankund_crm/`)

```bash
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build web --release
```

CI: `.github/workflows/ci_crm.yml` (touches `config.env` so the build can start).

## DSA app (`DSA-Banker-flutter app/`)

```bash
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
flutter build web --release
```

CI: `.github/workflows/ci_dsa.yml`. Android/iOS builds are separate workflows and only run on `master` or manual dispatch.

## Official site (`dhankund_official_site/`)

```bash
npm install --legacy-peer-deps
npm run lint
npm run build
```

CI: `.github/workflows/ci_official_site.yml`. The deploy workflow additionally runs `npm run build:cloudflare`.

## Manual checks before a PR

- API: `curl https://api.dhankund.com/api/health` after deploy.
- CRM/DSA/Site: open the live domain, check one real screen/page.
- Auth: log in with a real admin account (never commit the credentials).
- Files: upload and download one file through the API.

## What CI cannot check

- Flutter is not installed in every local environment. If `flutter` is missing, rely on `ci_crm` / `ci_dsa` and read their logs.
- Android/iOS signing and Play Store upload only run on `master` or manual dispatch.
- Push delivery needs a real device with the FCM client wired (planned).
