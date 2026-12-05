# Secrets

The repository is **public**. Every credential lives in **GitHub → Settings → Secrets and variables → Actions**. No secret value belongs in the repo, in `config.env`, or in Dart/JS source.

`API_BASE_URL` is a plain public URL (`https://api.dhankund.com`). It is stored as a secret only because the workflows read it that way; it is not sensitive.

## Cloudflare

| Secret | Used by | Purpose |
| --- | --- | --- |
| `CLOUDFLARE_API_TOKEN` | `deploy_api`, `crm_flutter_web_deploy`, `dsa_flutter_web_deploy`, `official_site_deploy` | `wrangler deploy`, D1/R2/secret commands |
| `CLOUDFLARE_ACCOUNT_ID` | same four | Cloudflare account id |
| `D1_DATABASE_ID` | `deploy_api` | injected into `wrangler.toml` as the `DB` database id |

## API Worker secrets (set with `wrangler secret put --env production`)

| Secret | Required | Purpose |
| --- | --- | --- |
| `SESSION_SECRET` | yes | HS256 JWT signing key and private file URL signatures |
| `ADMIN_EMAIL` | yes | bootstrap admin account + CRM login smoke test |
| `ADMIN_PASSWORD` | yes | bootstrap admin password + CRM login smoke test |
| `FIREBASE_PROJECT_ID` | optional | FCM project id (default `dhankund`) |
| `FIREBASE_SERVICE_ACCOUNT` | optional | full FCM service-account JSON |
| `WHATSAPP_ACCESS_TOKEN` | optional | WhatsApp Cloud API token |
| `WHATSAPP_PHONE_NUMBER_ID` | optional | sending number id |
| `WHATSAPP_BUSINESS_ACCOUNT_ID` | optional | WABA id |
| `WHATSAPP_VERIFY_TOKEN` | optional | webhook challenge token |
| `WHATSAPP_APP_SECRET` | optional | verifies `X-Hub-Signature-256` |
| `WHATSAPP_WEBHOOK_PATH_SECRET` | optional | secret path segment for the webhook |
| `WHATSAPP_API_VERSION` | optional | defaults to `v21.0` |
| `RESEND_API_KEY` | optional | Resend API key for outbound email (password-reset OTP, contact form, broadcasts) |
| `EMAIL_FROM` | optional | sender override, defaults to `Dhankund <noreply@dhankund.com>` |

Push, WhatsApp and email are optional: when their secrets are absent the related routes fail gracefully and every other route keeps working. Without `RESEND_API_KEY` (and without a Cloudflare `SEB` binding) email-only routes return `503` with a clear message.

## Firebase client configuration

These are **not** server secrets; they identify the app to Firebase.

| Secret | Used by | Purpose |
| --- | --- | --- |
| `DSA_FIREBASE_ANDROID` | `dsa_android_*`, `crm_android_apk_build` | writes `google-services.json` for the DSA app |
| `DSA_FIREBASE_IOS` | `dsa_ios_build`, `crm_ios_build` | writes `GoogleService-Info.plist` for the DSA app |
| `CRM_FIREBASE_ANDROID` | `crm_android_apk_build`, `dsa_android_*` | writes `google-services.json` for the CRM |
| `CRM_FIREBASE_IOS` | `crm_ios_build`, `dsa_ios_build` | writes `GoogleService-Info.plist` for the CRM |

`google-services.json` files are committed in both `android/app/` folders. The iOS plists are generated in CI from the secrets above.

## Android signing

| Secret | Used by |
| --- | --- |
| `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` | `crm_android_apk_build` |
| `DSA_KEYSTORE_BASE64`, `DSA_KEYSTORE_PASSWORD`, `DSA_KEY_ALIAS`, `DSA_KEY_PASSWORD` | `dsa_android_apk_build`, `dsa_android_aab_build`, `dsa_android_internal_build` |
| `PLAY_STORE_SERVICE_ACCOUNT_JSON` | `dsa_android_aab_build`, `dsa_android_internal_build` |

## App configuration

| Secret | Used by |
| --- | --- |
| `API_BASE_URL` | `crm_android_apk_build`, `crm_ios_build`, `crm_flutter_web_deploy`, `dsa_flutter_web_deploy` |

The DSA APK/AAB/iOS workflows hardcode `https://api.dhankund.com` in `config.env` because the URL is public.

## Removed / never add back

- `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_S3_BUCKET_NAME`, `AWS_S3_REGION`, `AWS_S3_ENDPOINT` — the apps moved to R2 and no longer read them. They were removed from the workflows.
- `firebase.json`, `.firebaserc`, `firestore.rules` — Firestore artifacts. FCM does not need them.

## Adding a new secret

1. Add it in GitHub → Settings → Secrets and variables → Actions.
2. Inject it in the matching workflow (`deploy_api.yml` for Worker secrets).
3. Document it in this file and in `docs/WHATSAPP_MODULE.md` if it is WhatsApp-related.
4. Never commit a value, never echo it, never print it in a log.
