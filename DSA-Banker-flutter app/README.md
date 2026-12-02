# Dhankund DSA / Banker app

Flutter app for Dhankund's DSA (Direct Selling Agent) network. One codebase serves four roles — **DSA**, **Banker**, **Partner**, and **Customer** — on Android, iOS, and Web.

- Android application id: `com.dhankund.banker` (Play Store)
- Web: https://dsa.dhankund.com
- Package name: `my_flutter_app`

## Architecture

- **Frontend:** Flutter (Android APK/AAB, iOS, Web).
- **Web hosting:** Cloudflare Workers with Assets (`wrangler.toml`, `[assets] directory = "build/web"`).
- **API:** the shared Hono.js Worker at `api.dhankund.com` (`../worker.js` + `../worker/`).
- **Database:** Cloudflare D1 `dhankund-crm`, reached only through the API.
- **Files:** Cloudflare R2 `dhankund-storage`, through the API.
- **Push:** Firebase Cloud Messaging only.

## Project layout

```
lib/
├── main.dart                 # dotenv → ApiClient.init → loadSession → runApp
├── services/
│   ├── api_service.dart      # ApiClient + all HTTP calls
│   ├── auth_service.dart
│   └── cloudflare_r2_service.dart
└── presentation/
    ├── auth/                 # login, signup, forgot password, biometric wrapper
    ├── b2b_network/          # DSA / Banker / Builder-Broker forms
    ├── customer_app/         # loan, EMI, insurance, financial checkup
    ├── partner_app/          # referral dashboard, refer a friend
    └── shared/               # home, profile, dashboard, banners, support
```

## Local development

```bash
flutter pub get
flutter analyze
flutter test
flutter build web --release     # output: build/web
flutter build apk --release     # on-device testing only
```

`config.env` must contain `API_BASE_URL=https://api.dhankund.com` for local runs. It is not a secret.

## Deployment

Production is deployed only by GitHub Actions on a push to `master`:

| Workflow | Result |
| --- | --- |
| `ci_dsa.yml` | analyze + test + web build on every PR |
| `dsa_flutter_web_deploy.yml` | Web → `dsa.dhankund.com` |
| `dsa_android_apk_build.yml` | release APK artifact |
| `dsa_android_aab_build.yml` | Play Store AAB |
| `dsa_android_internal_build.yml` | Internal testing AAB |
| `dsa_ios_build.yml` | unsigned iOS build |

Do not run `wrangler deploy` locally.

## Rules for contributors and agents

Read `AGENTS.md` at the repository root, then `.agents/rules/dhankund-dsa.md` in this folder before changing code.
