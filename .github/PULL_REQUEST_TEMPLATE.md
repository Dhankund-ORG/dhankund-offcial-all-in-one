## What changed

<!-- One or two sentences. -->

## Why

<!-- The problem this solves. Link the issue if there is one. -->

## Project(s) touched

- [ ] Shared API (`worker.js`, `worker/`, `schema.sql`, `test/`)
- [ ] CRM (`dhankund_crm/`)
- [ ] DSA app (`DSA-Banker-flutter app/`)
- [ ] Official site (`dhankund_official_site/`)
- [ ] CI / workflows (`.github/workflows/`)
- [ ] Docs / agent rules (`docs/`, `.agents/`, `AGENTS.md`)

## Verification

- [ ] `npm test` passes (API)
- [ ] `flutter analyze` + `flutter test` pass (Flutter)
- [ ] `npm run build` passes (site)
- [ ] Manual check on the affected screen/page

<!-- Add commands, screenshots, or log excerpts. Never paste secrets. -->

## Checklist

- [ ] No Cloudflare Pages, no `wrangler pages deploy`, no `pages_build_output_dir`
- [ ] No Firestore/Firebase Auth/Storage/Hosting; FCM only if Firebase is used
- [ ] No secret, keystore, service-account JSON, or `.env` committed
- [ ] `docs/` updated if behaviour, secrets, or deployment changed
- [ ] Work is on a feature branch, not `master`
