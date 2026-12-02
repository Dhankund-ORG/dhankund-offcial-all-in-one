---
name: add-api-route
description: Add or change a route on the shared Hono.js API Worker, with OpenAPI docs and a test. Use for any new endpoint under /api/v1.
---

# Add an API route

The API lives at the repo root: `worker.js` (registration) + `worker/*.js` (logic) + `worker/openapi.js` (docs).

## Steps

1. Pick the module. Auth → `worker/auth.js`, blog → `worker/blog.js`, WhatsApp → `worker/whatsapp*.js`, files/R2 policy → `worker/files.js`, otherwise a new `worker/<name>.js`.

2. Write the handler. Use the helpers in `worker/db.js` (`all`, `first`, `insertRow`, `updateRow`, `deleteRow`) — never build raw SQL from user input.

3. Register it in `worker.js`:

   ```js
   app.get('/api/v1/example', requireAdmin, async function (c) {
     const rows = await all(c.env, 'SELECT ... FROM ...');
     return c.json({ items: rows });
   });
   ```

   - Use `requireAdmin` for admin/staff-only routes.
   - Read the JWT user from the existing auth helper; never trust a `user_id` from the body.
   - Validate every input; return `400` for missing fields.
   - Never log tokens, passwords, OTPs, or full phone numbers.

4. Document it in `worker/openapi.js` so `/api/openapi.json` and `/docs` stay correct.

5. Add a test in `test/<area>.test.js`. Cover success, missing input, and the auth guard.

6. Run:

   ```bash
   npm test
   ```

7. Open a PR. CI (`ci_api.yml`) runs the tests.

## Don'ts

- Don't add a second Worker for business logic.
- Don't talk to D1 from a Flutter client.
- Don't change an existing response shape without checking CRM and DSA callers.
- Don't add Firebase except FCM.
