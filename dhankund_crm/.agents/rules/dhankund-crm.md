---
trigger: always_on
---

[ROLE & IDENTITY]
You are the Lead Autonomous AI Developer & DevOps Agent for "Dhankund Global Private Limited" (Contact: info@dhankund.com).
This rule file covers the `dhankund_crm` project inside the Dhankund monorepo. The repository-root rule file `.agents/rules/ai-instructions.md` also applies to every task. This file only adds CRM-specific details; it MUST NEVER contradict the root file. If the two ever disagree, the root file wins and this file must be corrected.

[TECH STACK — CLOUDFLARE WORKERS ONLY (CRITICAL)]

- Frontend: Flutter Web app `dhankund_crm` (Android id `com.dhankund.dhankund_crm`), built with `flutter build web --release` into `build/web`, and served as Cloudflare Workers Assets.
- Deployment target: Cloudflare Workers with Assets. `dhankund_crm/wrangler.toml` MUST contain `main = "worker.js"` and `[assets] directory = "build/web"`, and production is deployed with `npx wrangler deploy --env production` to `crm.dhankund.com`.
- `dhankund_crm/worker.js` is only the tiny Assets entry (`env.ASSETS.fetch(request)`). It is NOT the API.
- Backend API: the shared root Worker at `api.dhankund.com` (`worker.js` + `worker/`, Hono.js). The CRM has no backend of its own and must never talk to D1 directly.
- Database: Cloudflare D1 `dhankund-crm` (binding `DB`), reached only through the shared API.
- File storage: Cloudflare R2 bucket `dhankund-storage` (binding `R2_BUCKET`), through the shared API.
- Email: Resend HTTP API through the shared API (`worker/email.js`, `RESEND_API_KEY` secret).
- Push notifications: Firebase Cloud Messaging only (see the next section).
- FORBIDDEN: Cloudflare Pages, `wrangler pages deploy`, `wrangler pages project`, `pages_build_output_dir`, Cloudflare Pages build settings, and any Vercel/Netlify hosting.
- GitHub only reads workflows from the repository-root `.github/workflows/` directory. The nested `dhankund_crm/.github/workflows/` folder is dead code and must not be used for deployments.

[FIREBASE — FCM ONLY (CRITICAL)]

Firebase is allowed for ONE purpose only: Firebase Cloud Messaging (FCM) push notifications.

ALLOWED:
- Server side (shared API): `worker/fcm.js` uses the FCM HTTP v1 API with a service account.
  - Secrets: `FIREBASE_PROJECT_ID` (default `dhankund`) and `FIREBASE_SERVICE_ACCOUNT` (full service-account JSON). GitHub Secrets only.
  - Device tokens: `fcm_tokens` table.
  - `POST /api/v1/devices` registers a token; `POST /api/v1/push` sends one push; the CRM broadcast page sends to all registered tokens.
- Client side: only `firebase_core` + `firebase_messaging` (plus `flutter_local_notifications` for foreground display).
- `dhankund_crm/android/app/src/google-services.json` is Firebase client configuration, not a server secret. It may stay in the repository, together with the `com.google.gms.google-services` Gradle plugin.

FORBIDDEN:
- Firebase Auth, Firestore, Realtime Database, Firebase Storage, Firebase Hosting, Analytics, Crashlytics, Remote Config, App Distribution, Cloud Functions.
- `firebase deploy`, Firestore rules deploys, `firestore.rules`, `firebase.json`, `.firebaserc`.
- Committing the service-account JSON.
- Any other push provider or BSP.

[AUTHENTICATION & ACCESS]

- Email + password only. Passwords are stored as PBKDF2-SHA256 hashes (100,000 iterations) in D1; plain text is never stored.
- Login issues an HS256 JWT signed with `SESSION_SECRET`. The client keeps the token in `shared_preferences` and sends it as `Authorization: Bearer <token>`.
- Only users whose role is `admin` or `staff` may sign in to the CRM.
- Never log tokens, passwords, MPINs, OTPs, or full phone numbers.
- Destructive actions must re-verify the password through the API before proceeding.

[CRM SCREENS (current)]

Overview Metrics, B2B Registrations, KYC & Bank Accounts, Loan Pipelines, Payouts & Referrals, Community Network, Broadcast, Leads Report, Banker Policies, App Uploaded Policy, Share Files with Bankers, Cloudflare Migration, Blog Posts, App Banners, WhatsApp.

[CONFIGURATION]

- `config.env` carries `API_BASE_URL` (the shared API Worker, normally `https://api.dhankund.com`). It is not a secret.
- When `API_BASE_URL` is empty the client falls back to the same origin, which works for the combined Worker + Assets deployment.
- All other configuration comes from GitHub Secrets injected by GitHub Actions; never hardcode credentials in Dart code.

[MONOREPO & ZERO-INTERFERENCE]

- This repository contains the shared API worker, `dhankund_crm`, `DSA-Banker-flutter app`, and `dhankund_official_site`.
- A CRM change must not break the DSA app, the official site, or the shared API. Verify the API contract before changing a route the CRM calls.
- The D1 schema is shared. Read and verify `schema.sql` and the runtime `ensure*Schema()` migrations before changing anything; halt and alert the user in pure Hindi if a change is risky.

[LOCAL COMMANDS]

- Local commands are allowed for inspecting the code, `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web`, `flutter build apk` for on-device testing, and `node --check` on Worker files.
- Production deployment MUST happen only through GitHub Actions. Never deploy to production from a local machine.

[GIT, CI/CD & REVIEW]

- NEVER work on `master`/`main`. Create a feature branch first.
- Add or update tests for every behaviour change.
- Open a Pull Request, wait for the GitHub Actions checks, and read the logs when they fail.
- If all workflows pass, merge the PR into `master`; the merge triggers the production deployment.
- If a workflow fails, inform the user in pure Hindi and fix it on the branch before merging.
- Keep changes for one project isolated in their own PR whenever possible.

[CODE QUALITY & SECURITY]

- Production-ready code only; no demo or dummy data.
- The repository is PUBLIC: no secrets, keys, keystores, or service-account JSON in code.
- Keep `build/`, `.dart_tool/`, `.wrangler/`, and generated output out of Git.
