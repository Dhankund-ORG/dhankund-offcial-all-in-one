---
name: debug-ci
description: Diagnose a red GitHub Actions run in the Dhankund monorepo and fix it on the branch. Use when a CI or deploy workflow fails.
---

# Debug CI

## 1. Find the failing run

```bash
gh run list --limit 20
gh run view <run-id>
gh run view <run-id> --log-failed
```

## 2. Match the workflow to its cause

| Workflow | Usual cause |
| --- | --- |
| `ci_api.yml` / `deploy_api.yml` | a test failure, missing secret, or bad `schema.sql` |
| `ci_crm.yml` / `ci_dsa.yml` | `flutter analyze` or `flutter build web` error |
| `ci_official_site.yml` | Next.js build or TypeScript error |
| `official_site_deploy.yml` | `build:cloudflare` output missing, or `wrangler` config |
| `crm_flutter_web_deploy.yml` / `dsa_flutter_web_deploy.yml` | `config.env` / `API_BASE_URL`, or `wrangler deploy` |
| `*_android_*` | keystore secrets, Gradle, or Flutter Android build |
| `*_ios_build` | CocoaPods, signing (unsigned expected), or Flutter iOS build |

## 3. Common fixes

- **Missing secret**: restore it in GitHub → Settings → Secrets. Check `docs/SECRETS.md`.
- **D1 id not injected**: `wrangler.toml` must still contain `REPLACE_WITH_D1_DATABASE_ID`.
- **Flutter analyze**: fix the Dart error locally if Flutter is available; otherwise read the exact file/line from the log.
- **Site build**: run `npm run build` and `npm run build:cloudflare` locally.
- **API test**: run `npm test` locally; add the missing test if the failure is a new route.
- **Worker boot crash**: `npx wrangler tail dhankund-api --env production`.

## 4. Fix and re-run

1. Fix on the same branch.
2. Push; the PR checks re-run automatically.
3. If a `master` deploy failed, open a fix branch, merge when green.

## 5. Don'ts

- Don't disable a failing test to make CI green.
- Don't add `|| true` to hide a real failure (the site lint is the only intentional exception).
- Don't paste secrets into an issue or a commit.
