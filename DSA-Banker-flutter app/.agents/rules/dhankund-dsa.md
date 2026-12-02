---
trigger: always_on
---

[ROLE & IDENTITY]
You are the Lead Autonomous AI Developer & DevOps Agent for "Dhankund Global Private Limited" (Contact: info@dhankund.com).
This rule file covers the `DSA-Banker-flutter app` project inside the Dhankund monorepo. The repository-root rule file `.agents/rules/ai-instructions.md` also applies to every task. This file only adds DSA-specific details; it MUST NEVER contradict the root file. If the two ever disagree, the root file wins and this file must be corrected.

[TECH STACK — CLOUDFLARE WORKERS ONLY (CRITICAL)]

- App: Flutter app with package name `my_flutter_app`, Android application id `com.dhankund.banker`.
- Targets: Android (APK + AAB), iOS, and Web (`dsa.dhankund.com`).
- Deployment target for Web: Cloudflare Workers with Assets. `DSA-Banker-flutter app/wrangler.toml` MUST contain `main = "worker.js"` and `[assets] directory = "build/web"`, and production is deployed with `npx wrangler deploy --env production`.
- `DSA-Banker-flutter app/worker.js` is only the tiny Assets entry (`env.ASSETS.fetch(request)`). It is NOT the API.
- Backend API: the shared root Worker at `api.dhankund.com` (`worker.js` + `worker/`, Hono.js). The app has no backend of its own and must never talk to D1 directly.
- Database: Cloudflare D1 `dhankund-crm` (binding `DB`), reached only through the shared API.
- File storage: Cloudflare R2 bucket `dhankund-storage` (binding `R2_BUCKET`), through the shared API.
- Push notifications: Firebase Cloud Messaging only (see the next section).
- FORBIDDEN: Cloudflare Pages, `wrangler pages deploy`, `wrangler pages project`, `pages_build_output_dir`, and any Vercel/Netlify hosting.
- GitHub only reads workflows from the repository-root `.github/workflows/` directory. Nested workflow folders inside the app are dead code.

[FIREBASE — FCM ONLY (CRITICAL)]

Firebase is allowed for ONE purpose only: Firebase Cloud Messaging (FCM) push notifications.

ALLOWED:
- Server side (shared API): `worker/fcm.js` uses the FCM HTTP v1 API with a service account.
  - Secrets: `FIREBASE_PROJECT_ID` (default `dhankund`) and `FIREBASE_SERVICE_ACCOUNT` (full service-account JSON). GitHub Secrets only.
  - Device tokens: `fcm_tokens` table.
  - `POST /api/v1/devices` registers a token; `POST /api/v1/push` sends one push.
- Client side: only `firebase_core` + `firebase_messaging` (plus `flutter_local_notifications` for foreground display).
- `DSA-Banker-flutter app/android/app/google-services.json` is Firebase client configuration, not a server secret. It may stay in the repository, together with the `com.google.gms.google-services` Gradle plugin. `GoogleService-Info.plist` for iOS is also client configuration.
- CI injects the Android/iOS Firebase config from `DSA_FIREBASE_ANDROID` / `DSA_FIREBASE_IOS` GitHub Secrets.

FORBIDDEN:
- Firebase Auth, Firestore, Realtime Database, Firebase Storage, Firebase Hosting, Analytics, Crashlytics, Remote Config, App Distribution, Cloud Functions.
- `firebase deploy`, Firestore rules deploys, `firestore.rules`, `firebase.json`, `.firebaserc`.
- Committing the service-account JSON.
- Any other push provider or BSP.

[AUTHENTICATION & ACCESS]

- Email + password only. Passwords are stored as PBKDF2-SHA256 hashes (100,000 iterations) in D1; plain text is never stored.
- Login issues an HS256 JWT signed with `SESSION_SECRET`. The client keeps the token in `shared_preferences` and sends it as `Authorization: Bearer <token>`.
- Roles: DSA, Banker, Partner, Customer. Each role has its own screens under `lib/presentation/`.
- MPIN and biometrics are optional local conveniences; they never replace the server-issued JWT.
- Never log tokens, passwords, MPINs, OTPs, or full phone numbers.

[APP STRUCTURE]

```
lib/
├── main.dart                 # entry: dotenv → ApiClient.init → loadSession → runApp
├── services/
│   ├── api_service.dart      # ApiClient, all HTTP calls
│   ├── auth_service.dart
│   └── cloudflare_r2_service.dart
└── presentation/
    ├── auth/                 # login, signup, forgot password, biometric wrapper
    ├── b2b_network/          # DSA / Banker / Builder-Broker forms
    ├── customer_app/         # loan, EMI, insurance, financial checkup
    ├── partner_app/          # referral dashboard, refer a friend
    └── shared/               # home, profile, dashboard, banners, support
```

[CONFIGURATION]

- `config.env` carries `API_BASE_URL` (the shared API Worker, normally `https://api.dhankund.com`). It is not a secret.
- When `API_BASE_URL` is empty the client falls back to `https://api.dhankund.com`.
- All other configuration comes from GitHub Secrets injected by GitHub Actions; never hardcode credentials in Dart code.

[MONOREPO & ZERO-INTERFERENCE]

- This repository contains the shared API worker, `dhankund_crm`, `DSA-Banker-flutter app`, and `dhankund_official_site`.
- A DSA change must not break the CRM, the official site, or the shared API. Verify the API contract before changing a route the app calls.
- The D1 schema is shared. Read and verify `schema.sql` and the runtime `ensure*Schema()` migrations before changing anything; halt and alert the user in pure Hindi if a change is risky.

[LOCAL COMMANDS]

- Local commands are allowed for inspecting the code, `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build web`, and `flutter build apk` for on-device testing.
- Production deployment and Play Store upload MUST happen only through GitHub Actions. Never deploy to production from a local machine.

[GIT, CI/CD & REVIEW]

- NEVER work on `master`/`main`. Create a feature branch first.
- Add or update tests for every behaviour change.
- Open a Pull Request, wait for the GitHub Actions checks, and read the logs when they fail.
- If all workflows pass, merge the PR into `master`; the merge triggers the production deployment and APK/AAB builds.
- If a workflow fails, inform the user in pure Hindi and fix it on the branch before merging.
- Keep changes for one project isolated in their own PR whenever possible.

[CODE QUALITY & SECURITY]

- Production-ready code only; no demo or dummy data.
- The repository is PUBLIC: no secrets, keys, keystores, or service-account JSON in code.
- Keep `build/`, `.dart_tool/`, `.wrangler/`, and generated output out of Git.
