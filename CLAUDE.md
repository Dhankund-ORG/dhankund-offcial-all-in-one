# Claude entry point

The canonical guide for this repository is [`AGENTS.md`](AGENTS.md). Read it first.

Then read the rule file for the project you are working on:

- Whole repo: `.agents/rules/ai-instructions.md`
- CRM: `dhankund_crm/.agents/rules/dhankund-crm.md`
- DSA app: `DSA-Banker-flutter app/.agents/rules/dhankund-dsa.md`
- Official site: `dhankund_official_site/.agents/rules/dhankund-site.md`

Hard constraints, in one line: Cloudflare Workers with Assets only (no Pages), Cloudflare D1 + R2, Firebase only for FCM, deploy only through GitHub Actions, never commit secrets, never work directly on `master`.
