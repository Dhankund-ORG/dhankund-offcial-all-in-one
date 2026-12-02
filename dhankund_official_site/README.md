# Dhankund Official Site

The public website for Dhankund Global Private Limited. Built with **Next.js 15 (App Router)**, **React 19**, and **Tailwind CSS 4**, and deployed to **Cloudflare Workers with Assets** at `www.dhankund.com`.

## Deployment target: Workers, not Pages

This project does **not** use Cloudflare Pages or Vercel.

- `wrangler.toml` contains `main = "worker.js"` and `[assets] directory = ".vercel/output/static"`.
- Production is deployed with `npx wrangler deploy --env production` from GitHub Actions.
- The build script is named `build:cloudflare`. It uses `@cloudflare/next-on-pages`, which only produces Worker-compatible output; the deployment target is still a Worker.
- `apex_redirect_worker.js` (deployed with `wrangler.apex.toml`) 301-redirects `dhankund.com` to `www.dhankund.com`.

## How the site is served

| Piece | What it does |
| --- | --- |
| `src/app/` | Next.js App Router pages: Home, About, Contact, Privacy, Terms |
| `worker.js` | Worker entry. Wraps the next-on-pages output and adds live routes: `/blog`, `/blog/:slug`, `/blog/admin`, `/sitemap.xml`, `/robots.txt`, `/api/contact` |
| `functions/api/` | Pages-style function handlers kept for compatibility (`contact`, `upload`, `download`) |
| `public/` | Static files (logo, robots.txt, images) |
| `worker.js` → `getApiBase()` | All business data comes from the shared API at `https://api.dhankund.com` |

The contact form posts to `/api/contact`, which syncs the lead to the CRM (`/api/v1/contact-lead`) and sends an email through the Cloudflare `send_email` binding.

## Local development

```bash
npm install
npm run dev        # http://localhost:3000
npm run lint
```

## Build

```bash
npm run build              # plain Next.js build
npm run build:cloudflare   # next-on-pages output for Workers (.vercel/output/static)
```

`npm run build:cloudflare` is the command used by CI.

## Deploy

Pushing to `master` runs `.github/workflows/official_site_deploy.yml`:

1. Install dependencies.
2. `npm run build:cloudflare`.
3. `npx wrangler deploy --env production` (site Worker on `www.dhankund.com`).
4. `npx wrangler deploy --config wrangler.apex.toml --env production` (apex redirect Worker).

Required GitHub Secrets: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`.

## Notes

- Business data, blog content, and uploads live in the shared API Worker (D1 + R2), not in this project.
- No credentials are stored in the repository; everything comes from GitHub Secrets at deploy time.
- Firebase is not used by this project.
