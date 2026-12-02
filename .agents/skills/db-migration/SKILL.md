---
name: db-migration
description: Change the shared Cloudflare D1 schema safely across all four products. Use when adding a table, column, or index.
---

# Database migration

One D1 database (`dhankund-crm`, binding `DB`) is shared by the API, CRM, DSA app, and site. A careless change can break all of them.

## Steps

1. Read `schema.sql` and the matching `ensure*Schema()` function in `worker.js`. They must describe the same schema.

2. Make the change **additive**:
   - New table → `CREATE TABLE IF NOT EXISTS ...` in both places.
   - New column → `ALTER TABLE ... ADD COLUMN ...` guarded by a check in `ensure*Schema()`.
   - Never drop or rename a column that production code still reads.

3. Update `schema.sql`.

4. Update the `ensure*Schema()` function in `worker.js` so a deploy on an existing database also gets the change.

5. Add a test in `test/migration.test.js` that asserts the new table/column exists after migration.

6. Run:

   ```bash
   npm test
   ```

7. Open a PR. On merge, `deploy_api.yml` runs `schema.sql` against production D1 before deploying the Worker.

## Check before merging

- Does any CRM screen or DSA screen read the changed table/column?
- Is the change safe on a database that already has rows?
- Is there a backfill needed? If yes, do it in a separate, idempotent step.

If the change is risky, stop and explain the risk to the user before proceeding.
