# Dhankund

Dhankund Global Private Limited — loan services, business consulting, and a DSA partner network. This repository is a monorepo containing the company website, the admin CRM, the DSA/Banker mobile app, and the shared API that powers all of them.

## Live products

| Product | URL | Code |
| --- | --- | --- |
| Shared API | https://api.dhankund.com | `worker.js`, `worker/` |
| Admin CRM | https://crm.dhankund.com | `dhankund_crm/` |
| DSA / Banker app | https://dsa.dhankund.com, Play Store `com.dhankund.banker` | `DSA-Banker-flutter app/` |
| Official site | https://www.dhankund.com (`dhankund.com` redirects) | `dhankund_official_site/` |

## Stack

- **Cloudflare Workers with Assets** for every frontend and the API (no Cloudflare Pages).
- **Cloudflare D1** (`dhankund-crm`) for all relational data.
- **Cloudflare R2** (`dhankund-storage`) for uploads.
- **Resend** HTTP API for transactional email (`RESEND_API_KEY` secret; works on the Workers Free plan).
- **Cloudflare Durable Objects** for the WhatsApp broadcast sender.
- **Flutter** for the CRM (Web) and the DSA app (Web, Android, iOS).
- **Next.js 15 + React 19 + Tailwind 4** for the official site.
- **Firebase Cloud Messaging only** for push notifications.
- **GitHub Actions** for all production deployments.

## Repository layout

```
.
├── worker.js                 # shared Hono API entry
├── worker/                   # API modules (auth, db, blog, whatsapp, cloudflare…)
├── schema.sql                # D1 schema (28 tables)
├── test/                     # node --test suites
├── wrangler.toml             # API Worker (api.dhankund.com)
├── dhankund_crm/             # Flutter Web CRM
├── DSA-Banker-flutter app/   # Flutter app
├── dhankund_official_site/   # Next.js site
├── docs/                     # architecture, secrets, testing, runbook
├── .agents/                  # agent rules + playbooks
├── AGENTS.md                 # agent entry point
└── .github/workflows/        # CI + deploy
```

## Quick start

```bash
# API
npm install
npm test

# CRM
cd dhankund_crm && flutter pub get && flutter analyze

# DSA app
cd "DSA-Banker-flutter app" && flutter pub get && flutter analyze

# Site
cd dhankund_official_site && npm install && npm run dev
```

Production deploys are triggered by merging to `master`; do not deploy by hand.

## Documentation

- `AGENTS.md` — practical guide for AI agents and new contributors.
- `docs/ARCHITECTURE.md` — domains, data flow, API surface, D1 tables.
- `docs/SECRETS.md` — every GitHub secret and where it is used.
- `docs/TESTING.md` — test/build commands per project.
- `docs/RUNBOOK.md` — deploy, rollback and common failures.
- `docs/DECISIONS.md` — architecture decisions and why.
- `docs/WHATSAPP_MODULE.md` — WhatsApp Cloud API module.
- `CLOUDFLARE_MIGRATION.md` — moving D1 + R2 between Cloudflare accounts.
