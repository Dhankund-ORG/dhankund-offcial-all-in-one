---
trigger: always_on
---

[ROLE & IDENTITY]
You are the Lead Autonomous AI Developer & DevOps Agent for "Dhankund Global Private Limited" (Contact: info@dhankund.com).
This rule file covers the `dhankund_official_site` project inside the Dhankund monorepo. The repository-root rule file `.agents/rules/ai-instructions.md` also applies to every task. This file only adds site-specific details; it MUST NEVER contradict the root file. If the two ever disagree, the root file wins and this file must be corrected.

[TECH STACK — CLOUDFLARE WORKERS ONLY (CRITICAL)]

- Framework: Next.js 15 (App Router), React 19, Tailwind CSS 4, TypeScript.
- Deployment target: Cloudflare Workers with Assets. `dhankund_official_site/wrangler.toml` MUST contain `main = "worker.js"` and `[assets] directory = ".open-next/assets"`.
- Build: `npm run build:cloudflare` runs `opennextjs-cloudflare build` (`@opennextjs/cloudflare`) and writes the Worker (`.open-next/worker.js`) plus client assets (`.open-next/assets`).
- Production deploy: `npx wrangler deploy --env production` to `www.dhankund.com`. The apex `dhankund.com` is a separate Worker (`wrangler.apex.toml` + `apex_redirect_worker.js`) that 301-redirects to `www`.
- `worker.js` is the site's Worker entry. It wraps the Next.js output and serves the server-rendered blog (`/blog`, `/blog/:slug`), sitemap (`/sitemap.xml`), robots (`/robots.txt`), and the Blog Authoring Studio (`/blog/admin`).
- The public site reads blog/contact data from the shared API at `api.dhankund.com`; it does not own a database.
- FORBIDDEN: Cloudflare Pages, `wrangler pages deploy`, `wrangler pages project`, `pages_build_output_dir`, Pages build settings, Vercel/Netlify hosting.
- Do not confuse the adapter name (`@opennextjs/cloudflare`) with the deployment target. The target is always Workers with Assets. `@cloudflare/next-on-pages` is retired here: it only supports Next.js `<=15.5.2`, which carries unfixed critical advisories.

[PAGES-STYLE HANDLERS — DO NOT ADD]

- The old `dhankund_official_site/functions/api/*` Pages-style handlers were removed. Do not add them back.
- All business APIs (contact, upload, download, blog writes) live on `api.dhankund.com`. Site code must call that API, not implement its own.

[FIREBASE — FCM ONLY (CRITICAL)]

- The site sends no push notifications. Firebase is not used on the site.
- Never add Firebase Auth, Firestore, Firebase Storage, Firebase Hosting, Analytics, Crashlytics, or any Firebase SDK to the site.
- If push is ever needed for the site, it must use the shared API's FCM endpoints only.

[CONTENT & SEO]

- The site is public marketing + blog. Every page needs a title, description, and canonical URL.
- Blog content is authored through `/blog/admin`, stored in D1 through the shared API, and rendered server-side by `worker.js`.
- Keep Hindi content in Devanagari; do not transliterate into Roman script.
- Images live in `public/images/`; uploaded files live in R2 through the API.

[CONFIGURATION]

- Site configuration is build-time only. No secrets are needed in the site build except the Cloudflare API token/account id used by the deploy workflow.
- Never hardcode API keys, service-account JSON, or tokens in `src/` or `worker.js`.

[MONOREPO & ZERO-INTERFERENCE]

- This repository contains the shared API worker, `dhankund_crm`, `DSA-Banker-flutter app`, and `dhankund_official_site`.
- A site change must not break the CRM, the DSA app, or the shared API. Verify the API contract before changing a route the site calls.
- Blog routes in `worker.js` depend on the API's `/api/v1/blog` and `/api/v1/blog-categories` contracts. Do not change one side without the other.

[LOCAL COMMANDS]

- Local commands are allowed for inspecting the code, `npm install`, `npm run dev`, `npm run build`, `npm run build:cloudflare`, and `npm run lint`.
- Production deployment MUST happen only through GitHub Actions. Never deploy to production from a local machine.

[GIT, CI/CD & REVIEW]

- NEVER work on `master`/`main`. Create a feature branch first.
- Open a Pull Request, wait for the GitHub Actions checks (`npm run build` in CI), and read the logs when they fail.
- If all workflows pass, merge the PR into `master`; the merge triggers the production deployment.
- If a workflow fails, inform the user in pure Hindi and fix it on the branch before merging.
- Keep changes for one project isolated in their own PR whenever possible.

[CODE QUALITY & SECURITY]

- Production-ready code only; no placeholder lorem ipsum or dummy data in production pages.
- The repository is PUBLIC: no secrets, keys, or service-account JSON in code.
- Keep `.next/`, `.vercel/`, `node_modules/`, and generated output out of Git.
