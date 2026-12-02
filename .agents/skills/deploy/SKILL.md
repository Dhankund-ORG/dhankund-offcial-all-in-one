---
name: deploy
description: Deploy Dhankund to production safely through GitHub Actions, verify the live domains, and roll back if needed. Use when shipping a merged change or checking a deploy.
---

# Deploy

Production deploys are triggered by a push to `master`. Never run `wrangler deploy` locally.

## Merge gate (permanent)

Do not merge a PR until:

- every check is `success` (tests, builds, deploys, APK/AAB, iOS);
- any AI/automated review has finished and its valid comments are fixed or answered;
- there is no unresolved review thread and no merge conflict.

A pending, skipped, neutral or failed check blocks the merge. Never merge on a partial green.

## Steps

1. Confirm the branch is merged and `master` is up to date:

   ```bash
   git checkout master && git pull
   SHA=$(git rev-parse HEAD)
   ```

2. Watch the workflows for that commit:

   ```bash
   gh run list --commit "$SHA" --limit 20
   ```

   Expected: Deploy Shared API Worker, Deploy CRM Web, Deploy DSA Web, Deploy Official Site, Android APK ×2, iOS ×2.

3. If a run is red, open the log:

   ```bash
   gh run view <run-id> --log
   ```

   Fix on a new branch, open a PR, merge, and let CI redeploy.

4. Verify the live system:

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

   API/CRM/DSA/www = `200`, apex = `301`.

## Rollback

```bash
npx wrangler deployments list --name dhankund-api
npx wrangler rollback --name dhankund-api
```

Repeat for `dhankund-crm`, `dhankund-dsa-web`, `dhankund-official-site` if needed. D1 has no automatic rollback — write a corrective migration instead.

Full detail: `docs/RUNBOOK.md`.
