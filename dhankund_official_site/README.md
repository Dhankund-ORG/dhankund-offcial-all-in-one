# Dhankund Official Site

The public website for Dhankund Global Private Limited. Built with **Next.js 16 (App Router)**, **React 19**, and **Tailwind CSS 4**, and deployed to **Cloudflare Workers with Assets** at `www.dhankund.com`.

## Deployment target: Workers, not Pages

This project does **not** use Cloudflare Pages or Vercel.

- `wrangler.toml` contains `main = "worker.js"` and `[assets] directory = ".open-next/assets"`.
- Production is deployed with `npx wrangler deploy --env production` from GitHub Actions.
- The build script is named `build:cloudflare`. It uses `@opennextjs/cloudflare`, which emits a Worker (`.open-next/worker.js`) plus static assets; the deployment target is still a Worker.
- `apex_redirect_worker.js` (deployed with `wrangler.apex.toml`) 301-redirects `dhankund.com` to `www.dhankund.com`.

## How the site is served

| Piece | What it does |
| --- | --- |
| `src/app/` | Next.js App Router pages: Home, About, Contact, Privacy, Terms |
| `worker.js` | Worker entry. Wraps the OpenNext worker (`.open-next/worker.js`) and adds live routes: `/blog`, `/blog/:slug`, `/blog/admin`, `/sitemap.xml`, `/robots.txt`, `/api/contact` |
| `public/` | Static files (logo, robots.txt, images) |
| `worker.js` → `getApiBase()` | All business data comes from the shared API at `https://api.dhankund.com` |

The contact form posts to `/api/contact`, which syncs the lead to the CRM (`/api/v1/contact-lead`). The shared API owns the enquiry email and sends it through Resend (`RESEND_API_KEY`).

## SEO and social assets

- `src/lib/seo.ts` is the single source for the site URL, default title/description, keywords, the 1200×630 OG image, and the `pageMetadata()` helper used by every page.
- Each route exports its own `metadata` (title, description, canonical, Open Graph, Twitter, robots). The contact page is a server wrapper around the client `ContactForm`, so it can export metadata too.
- `src/app/layout.tsx` renders Organization/FinancialService + WebSite JSON-LD; the home page adds FAQPage JSON-LD.
- `public/og-image.png` is the social preview (PNG, not SVG, so WhatsApp/X/LinkedIn render it).
- `public/manifest.webmanifest`, `public/icons/*`, and `public/apple-touch-icon.png` provide the PWA/mobile icons.
- The Worker owns `/sitemap.xml` and `/robots.txt`. Do **not** add a Next.js `sitemap.ts` or `robots.ts`; they would conflict with the Worker routes. The sitemap includes blog cover images and the robots file disallows `/api/` and `/blog/admin`.
- Blog pages in `worker.js` emit canonical, Open Graph, Twitter and article meta, plus Article/FAQ JSON-LD.

## Local development

```bash
npm install
npm run dev        # http://localhost:3000
npm run lint
```

## Build

```bash
npm run build              # plain Next.js build
npm run build:cloudflare   # OpenNext Worker output for Workers (.open-next/)
```

`npm run build:cloudflare` is the command used by CI and by the deploy workflow.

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
