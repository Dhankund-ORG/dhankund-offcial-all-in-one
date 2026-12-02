import { defineCloudflareConfig } from "@opennextjs/cloudflare";

// The site is fully static (six prerendered routes) plus the custom Worker in
// `worker.js`, which serves the blog, sitemap, robots and the contact form.
// No ISR/queue/tag-cache bindings are needed, so the adapter defaults
// ("dummy" cache) are enough.
export default defineCloudflareConfig();
