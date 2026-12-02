# Contributing

This is a public monorepo. Read `AGENTS.md` first, then the rule file for the project you are changing:

- Whole repo: `.agents/rules/ai-instructions.md`
- CRM: `dhankund_crm/.agents/rules/dhankund-crm.md`
- DSA app: `DSA-Banker-flutter app/.agents/rules/dhankund-dsa.md`
- Official site: `dhankund_official_site/.agents/rules/dhankund-site.md`

## Workflow

1. Create a branch from `master`. Never commit to `master` directly.
2. Make the change and add/update tests.
3. Run the checks for your project (see `docs/TESTING.md`).
4. Open a pull request and fill in the template.
5. Wait for CI **and** any AI/automated review. Never merge while a check is pending, skipped, or a review comment is open.
6. Fix failures and valid review comments on the branch, then wait for the checks to run again.
7. Merge only when every check is green and the review gate is clear. The merge deploys to production.

## Branch names

| Prefix | Use |
| --- | --- |
| `feat/` | new feature |
| `fix/` | bug fix |
| `chore/` | tooling, docs, cleanup |
| `ci/` | workflow changes |
| `refactor/` | code change with no behaviour change |

Examples: `feat/fcm-client`, `fix/loan-pipeline-status`, `ci/dsa-aab`.

## Commit messages

Use a short imperative subject, optionally scoped:

```
feat(api): add device token registration guard
fix(crm): show empty state on leads report
docs: add architecture decision records
ci: drop unused AWS env from APK workflows
```

## Pull requests

- One concern per PR. Keep projects isolated when possible.
- Describe **what** changed, **why**, and **how it was verified**.
- Link the issue when there is one.
- Screenshots for UI changes.
- Never include secrets, keystores, service-account JSON, or `.env` files.
- Never introduce Cloudflare Pages or Firestore.

## Definition of done

- [ ] Branch, not `master`.
- [ ] `npm test` / `flutter analyze` / `npm run build` passes for the touched project.
- [ ] New behaviour has a test (API) or a manual test note (UI).
- [ ] `docs/` updated when behaviour, secrets, or deployment changed.
- [ ] PR opened, every check green, any AI/automated review resolved, merged.
- [ ] Deploy workflows checked after merge.

## Reporting bugs

Use `.github/ISSUE_TEMPLATE/bug_report.md`. Include the project, the expected and actual behaviour, and the failing workflow run or log excerpt (remove secrets).
