# Runbook

## 1. How production deploys work

- Merging a pull request into `master` triggers every deploy workflow.
- There are **no preview environments**. Every deploy goes to production.
- Never run `wrangler deploy` from a laptop.

Check a deploy:

```bash
gh run list --limit 20
gh run view <run-id> --log
```

Watch the commit you just merged:

```bash
SHA=$(git rev-parse HEAD)
gh run list --commit "$SHA" --limit 20
```

Expected on `master`: API, CRM Web, DSA Web, Official Site, Android APK ×2, iOS ×2.

## 2. Verify the live system

```bash
for u in \
  https://api.dhankund.com/api/health \
  https://crm.dhankund.com/ \
  https://dsa.dhankund.com/ \
  https://www.dhankund.com/ \
  https://dhankund.com/; do
  printf "%-45s " "$u"
  curl -sS -m 20 -o /dev/null -w "http=%{http_code}\n" "$u"
done
```

Healthy: API/CRM/DSA/www return `200`, apex returns `301`.

## 3. Rollback

Cloudflare keeps previous Worker versions.

1. Find the last good version:

   ```bash
   npx wrangler deployments list --name dhankund-api
   ```

2. Roll back (API example):

   ```bash
   npx wrangler rollback --name dhankund-api
   ```

   Do the same for `dhankund-crm`, `dhankund-dsa-web`, `dhankund-official-site`.

3. D1 has no automatic rollback. If a bad migration shipped, write a corrective migration in `schema.sql` + `ensure*Schema()` and deploy it. Never drop a column that production data still needs.

4. If a bad commit caused the problem, revert it on a branch, open a PR, and let CI deploy the fix.

## 4. Common CI failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| `D1_DATABASE_ID is missing` | GitHub secret removed | restore the secret |
| `D1 database id was not injected` | `wrangler.toml` no longer contains `REPLACE_WITH_D1_DATABASE_ID` | restore the placeholder |
| `flutter analyze` fails | real lint/type error | fix the Dart code |
| `flutter build web` fails | missing asset, bad import | read the log, fix locally if possible |
| Site `build:cloudflare` fails | Next.js build error or unsupported API | fix the page/route; check Node version |
| APK build fails at signing | keystore secret missing/wrong | check the `*_KEYSTORE_*` secrets |
| APK build fails with `Error reading Zip content from a SeekableByteChannel` | corrupted Android NDK download on the runner | the `Pre-install Android NDK` step retries it (`.github/scripts/install-android-ndk.sh`); re-run the job if it still fails |
| API health smoke test fails | Worker crashed on boot | `wrangler tail` / check the deploy log |
| `error code: 1101` on a CRM/DSA URL | unknown path with no SPA fallback | open a real app route; SPA fallback is a planned change |

## 5. Logs

- Worker runtime logs:

  ```bash
  npx wrangler tail dhankund-api --env production
  ```

- D1 query:

  ```bash
  npx wrangler d1 execute dhankund-crm --env production --remote --command "SELECT COUNT(*) FROM users;"
  ```

- R2 bucket:

  ```bash
  npx wrangler r2 bucket list
  ```

## 6. Secrets

- Values live only in GitHub Secrets and in Cloudflare (set by `deploy_api.yml`).
- To rotate: update the GitHub secret, then re-run `Deploy Shared API Worker` (manual dispatch) so `wrangler secret put` runs again.
- Full list: `docs/SECRETS.md`.

## 7. Database migration

1. Edit `schema.sql`.
2. Add the matching `ensure*Schema()` change in `worker.js`.
3. Add a test that asserts the new column/table exists in both places (see `test/production_hardening.test.js`, `test/referral.test.js`, `test/mpin_sync.test.js`).
4. Open a PR; CI runs the tests.
5. On merge, `deploy_api.yml` applies `schema.sql` to production D1 before deploying.

## 8. Push notifications

- Server: `worker/fcm.js`, secrets `FIREBASE_PROJECT_ID` + `FIREBASE_SERVICE_ACCOUNT`.
- If push is not configured, `/api/v1/push` fails but nothing else breaks.
- `POST /api/v1/devices` requires a Bearer token and stores the session user as the token owner.
- The Flutter clients do not register tokens yet; see `AGENTS.md` known gaps.

## 9. Private file downloads

- Public prefixes (blog, banners, bank policies, profile pictures, status media) download without a session.
- Private files (KYC, loans, banker IDs, bank proofs) return `401` without a Bearer token.
- To open a private file in a browser or `Image.network`, first call `POST /api/v1/files/sign` with `{ "key": "<r2 key>" }` and use the returned `url` (valid for 10 minutes).
- A `403` means the object belongs to another user, or it is a legacy private object with no owner metadata (admin/staff only).
- A `415` on upload means the content type is blocked (HTML/SVG/JS); a `413` means the file is over 25 MB.

## 10. Merge gate

- Merge only when every check on the PR is `success` and every AI/automated review comment is resolved.
- A pending, skipped, neutral or failed check blocks the merge.
- If a review comment is valid, fix it on the branch and wait for the review to run again.

## 11. Escalation

- If production is down and the cause is unclear, roll back first, then investigate.
- If a change is risky for the shared D1 schema, stop and ask the user before applying it.
