export const endpoints = [
  { method: 'GET', path: '/api/health', auth: false, summary: 'Health check' },
  { method: 'GET', path: '/api', auth: false, summary: 'API route index' },
  { method: 'GET', path: '/api/openapi.json', auth: false, summary: 'OpenAPI 3.1 spec' },
  { method: 'GET', path: '/docs', auth: false, summary: 'API docs' },
  { method: 'POST', path: '/api/v1/auth/signup', auth: false, summary: 'Email/password signup (dsa/banker/partner/customer)' },
  { method: 'POST', path: '/api/v1/auth/login', auth: false, summary: 'Email/password login (any role, JWT)' },
  { method: 'GET', path: '/api/v1/auth/me', auth: true, summary: 'Current session user' },
  { method: 'POST', path: '/api/v1/auth/logout', auth: true, summary: 'Logout' },
  { method: 'POST', path: '/api/v1/auth/verify-password', auth: true, summary: 'Verify password before destructive action' },
  { method: 'GET', path: '/api/v1/me/profile', auth: true, summary: 'Current user profile + completion flag' },
  { method: 'GET', path: '/api/v1/me/loans', auth: true, summary: 'Loans belonging to the current user' },
  { method: 'GET', path: '/api/v1/me/referrals', auth: true, summary: 'Referrals made by the current user' },
  { method: 'POST', path: '/api/v1/registrations', auth: true, summary: 'Submit a DSA/Banker/Partner registration' },
  { method: 'POST', path: '/api/v1/loans', auth: true, summary: 'Create loan application' },
  { method: 'POST', path: '/api/v1/referrals', auth: true, summary: 'Create referral' },
  { method: 'POST', path: '/api/v1/insurance-applications', auth: true, summary: 'Submit an insurance application' },
  { method: 'GET', path: '/api/v1/insurance-applications', auth: true, summary: 'List insurance applications (own; all for admin)' },
  { method: 'GET', path: '/api/v1/news-feed', auth: true, summary: 'List news feed' },
  { method: 'GET', path: '/api/v1/statuses', auth: true, summary: 'List status updates' },
  { method: 'GET', path: '/api/v1/admin-posts', auth: true, summary: 'List admin posts' },
  { method: 'GET', path: '/api/v1/blog', auth: false, summary: 'List published blog posts (public)' },
  { method: 'GET', path: '/api/v1/blog/{slug}', auth: false, summary: 'Get one published blog post by slug (public)' },
  { method: 'GET', path: '/api/v1/blog-categories', auth: false, summary: 'List blog categories (public)' },
  { method: 'POST', path: '/api/v1/blog-admin/login', auth: false, summary: 'Blog admin login with ID and password (restricted to 6268147177)' },
  { method: 'POST', path: '/api/v1/blog-admin/request-otp', auth: false, summary: 'Request OTP for blog admin (restricted to 6268147177)' },
  { method: 'POST', path: '/api/v1/blog-admin/verify-otp', auth: false, summary: 'Verify OTP and get admin session token' },
  { method: 'GET', path: '/api/v1/admin/blog', auth: 'admin', summary: 'List all blog posts incl. drafts (admin)' },
  { method: 'POST', path: '/api/v1/admin/blog', auth: 'admin', summary: 'Create a blog post (admin)' },
  { method: 'PUT', path: '/api/v1/admin/blog/{id}', auth: 'admin', summary: 'Update a blog post (admin)' },
  { method: 'DELETE', path: '/api/v1/admin/blog/{id}', auth: 'admin', summary: 'Delete a blog post (admin)' },
  { method: 'GET', path: '/api/v1/admin/blog-categories', auth: 'admin', summary: 'List blog categories (admin)' },
  { method: 'POST', path: '/api/v1/admin/blog-categories', auth: 'admin', summary: 'Create a blog category (admin)' },
  { method: 'DELETE', path: '/api/v1/admin/blog-categories/{id}', auth: 'admin', summary: 'Delete a blog category (admin)' },
  { method: 'GET', path: '/api/v1/bank-policies', auth: true, summary: 'List bank policies' },
  { method: 'POST', path: '/api/v1/devices', auth: true, summary: 'Register or refresh an FCM device token for the signed-in user' },
  { method: 'GET', path: '/api/v1/download/{filename}', auth: false, summary: 'Download a file from R2 (public prefixes open; private keys need a Bearer token or signed URL)' },
  { method: 'POST', path: '/api/v1/files/sign', auth: true, summary: 'Create a short-lived signed download URL for a private file' },
  { method: 'POST', path: '/api/v1/upload', auth: true, summary: 'Upload a file to R2 (owner metadata is recorded)' },
  { method: 'GET', path: '/api/v1/overview', auth: 'admin', summary: 'Accurate dashboard metrics, role breakdown, and 6-month registrations series (admin)' },
  { method: 'GET', path: '/api/v1/registrations', auth: 'admin', summary: 'List registrations by role incl. DSA, Banker, Partner, Customer, All (admin)' },
  { method: 'GET', path: '/api/v1/registrations/summary', auth: 'admin', summary: 'Pending approval counts per role and total registered users (admin)' },
  { method: 'PUT', path: '/api/v1/registrations/{id}', auth: 'admin', summary: 'Edit registration details and correct user role across registrations & users (admin)' },
  { method: 'PATCH', path: '/api/v1/registrations/{id}', auth: 'admin', summary: 'Update registration status (admin)' },
  { method: 'DELETE', path: '/api/v1/registrations/{id}', auth: 'admin', summary: 'Delete a registration record (admin)' },
  { method: 'POST', path: '/api/v1/admin/registered-users/export-link', auth: 'admin', summary: 'Create short-lived Excel download link for all registered users (admin)' },
  { method: 'GET', path: '/api/v1/admin/registered-users/export', auth: 'admin', summary: 'Download all registered users as Excel (.xls) workbook' },
  { method: 'GET', path: '/api/v1/kyc-bank-users', auth: 'admin', summary: 'List users for KYC/bank verification (admin)' },
  { method: 'PATCH', path: '/api/v1/users/{uid}/kyc', auth: 'admin', summary: 'Toggle KYC verification (admin)' },
  { method: 'POST', path: '/api/v1/users/{uid}/kyc/send-back', auth: 'admin', summary: 'Send back KYC details/proof to user with correction reason (admin)' },
  { method: 'PATCH', path: '/api/v1/users/{uid}/bank', auth: 'admin', summary: 'Toggle bank verification (admin)' },
  { method: 'POST', path: '/api/v1/users/{uid}/bank/send-back', auth: 'admin', summary: 'Send back Bank details/proof to user with correction reason (admin)' },
  { method: 'DELETE', path: '/api/v1/users/{uid}', auth: 'admin', summary: 'Delete a user record (admin)' },
  { method: 'GET', path: '/api/v1/loans', auth: 'admin', summary: 'List all loan applications (admin)' },
  { method: 'PUT', path: '/api/v1/loans/{id}', auth: 'admin', summary: 'Update loan application (admin)' },
  { method: 'PUT', path: '/api/v1/loans/{id}/financial-verifications', auth: 'admin', summary: 'Save applicant and co-applicant CIBIL, Bank Statement, and ITR verification records (admin)' },
  { method: 'POST', path: '/api/v1/loans/{id}/financial-fetch', auth: 'admin', summary: 'Trigger live provider fetch for CIBIL, Bank Statement, or ITR for applicant or co-applicant (admin)' },
  { method: 'PATCH', path: '/api/v1/loans/{id}/status', auth: 'admin', summary: 'Update loan status (admin)' },
  { method: 'DELETE', path: '/api/v1/loans/{id}', auth: 'admin', summary: 'Delete loan application / pipeline lead (primary admin only)' },
  { method: 'GET', path: '/api/v1/referrals', auth: 'admin', summary: 'List all referrals (admin)' },
  { method: 'PATCH', path: '/api/v1/referrals/{id}/status', auth: 'admin', summary: 'Update referral status (admin)' },
  { method: 'DELETE', path: '/api/v1/referrals/{id}', auth: 'admin', summary: 'Delete referral lead (primary admin only)' },
  { method: 'PATCH', path: '/api/v1/insurance-applications/{id}/status', auth: 'admin', summary: 'Update insurance application status (admin)' },
  { method: 'POST', path: '/api/v1/admin-posts', auth: 'admin', summary: 'Create admin post (admin)' },
  { method: 'POST', path: '/api/v1/bank-policies', auth: 'admin', summary: 'Create bank policy (admin)' },
  { method: 'PUT', path: '/api/v1/bank-policies/{id}', auth: 'admin', summary: 'Update bank policy (admin)' },
  { method: 'DELETE', path: '/api/v1/bank-policies/{id}', auth: 'admin', summary: 'Delete bank or app-uploaded policy (primary admin only)' },
  { method: 'GET', path: '/api/v1/broadcasts', auth: 'admin', summary: 'List broadcast history (admin)' },
  { method: 'POST', path: '/api/v1/broadcasts', auth: 'admin', summary: 'Create broadcast (admin)' },
  { method: 'POST', path: '/api/v1/push', auth: 'admin', summary: 'Send an FCM push notification (admin)' },
  { method: 'POST', path: '/api/v1/auth/forgot-password', summary: 'Send OTP to email for password reset' },
  { method: 'POST', path: '/api/v1/auth/verify-otp', summary: 'Verify OTP and get reset token' },
  { method: 'POST', path: '/api/v1/auth/reset-password', summary: 'Reset password using reset token' },
  { method: 'GET', path: '/api/v1/daily-leads', auth: 'admin', summary: 'List CRM daily leads (admin/staff)' },
  { method: 'POST', path: '/api/v1/daily-leads', auth: 'admin', summary: 'Create a CRM daily lead with attachments/call recordings' },
  { method: 'PUT', path: '/api/v1/daily-leads/{id}', auth: 'admin', summary: 'Update a CRM daily lead' },
  { method: 'PATCH', path: '/api/v1/daily-leads/{id}/status', auth: 'admin', summary: 'Update daily lead status or follow-up time' },
  { method: 'DELETE', path: '/api/v1/daily-leads/{id}', auth: 'admin', summary: 'Delete a daily lead' },
  { method: 'POST', path: '/api/v1/daily-leads/{id}/convert-to-loan', auth: 'admin', summary: 'One-click convert a daily lead to Loan Pipeline' },
  { method: 'POST', path: '/api/v1/daily-leads/assign', auth: 'admin', summary: 'Bulk-assign or split multiple daily leads across CRM employees (primary admin only)' },
  { method: 'GET', path: '/api/v1/crm-employees', auth: 'admin', summary: 'List active CRM staff employees with designation and assigned lead counts' },
  { method: 'PATCH', path: '/api/v1/crm-employees/{id}', auth: 'admin', summary: 'Update CRM employee name and designation (primary admin only)' },
  { method: 'GET', path: '/api/v1/employee-targets', auth: 'admin', summary: 'List employee targets & live progress (all 5 employees for primary admin; own only for staff)' },
  { method: 'POST', path: '/api/v1/employee-targets', auth: 'admin', summary: 'Assign target to one or all 5 CRM employees (primary admin only)' },
  { method: 'PUT', path: '/api/v1/employee-targets/{id}', auth: 'admin', summary: 'Update an employee target (primary admin only)' },
  { method: 'DELETE', path: '/api/v1/employee-targets/{id}', auth: 'admin', summary: 'Delete an employee target (primary admin only)' },
  { method: 'GET', path: '/api/v1/crm-staff', auth: 'admin', summary: 'List CRM admin/staff accounts (main admin only)' },
  { method: 'POST', path: '/api/v1/crm-staff', auth: 'admin', summary: 'Create CRM staff account (main admin only)' },
  { method: 'PATCH', path: '/api/v1/crm-staff/{id}', auth: 'admin', summary: 'Update or deactivate CRM staff account (main admin only)' },
  { method: 'GET', path: '/api/v1/crm-chat/employees', auth: 'admin', summary: 'List active CRM employees for internal office chat' },
  { method: 'POST', path: '/api/v1/crm-chat/ws-ticket', auth: 'admin', summary: 'Issue short-lived WebSocket ticket for real-time office chat' },
  { method: 'GET', path: '/api/v1/crm-chat/ws', auth: 'admin', summary: 'WebSocket upgrade endpoint for CRM internal office chat' },
  { method: 'GET', path: '/api/v1/crm-chat/rooms', auth: 'admin', summary: 'List direct and group office chat rooms for current employee' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/direct', auth: 'admin', summary: 'Start or open a 1-to-1 office chat with a colleague' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/group', auth: 'admin', summary: 'Create an internal office chat group' },
  { method: 'GET', path: '/api/v1/crm-chat/rooms/{roomId}', auth: 'admin', summary: 'Get office chat room details and members' },
  { method: 'PATCH', path: '/api/v1/crm-chat/rooms/{roomId}', auth: 'admin', summary: 'Update office group name or description' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/{roomId}/members', auth: 'admin', summary: 'Add employees to an office chat group' },
  { method: 'DELETE', path: '/api/v1/crm-chat/rooms/{roomId}/members/{userId}', auth: 'admin', summary: 'Remove an employee or leave an office chat group' },
  { method: 'GET', path: '/api/v1/crm-chat/rooms/{roomId}/messages', auth: 'admin', summary: 'List messages in an office chat room' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/{roomId}/messages', auth: 'admin', summary: 'Send a text or private media message in office chat' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/{roomId}/messages/{messageId}/react', auth: 'admin', summary: 'Toggle an emoji reaction on an office chat message' },
  { method: 'DELETE', path: '/api/v1/crm-chat/rooms/{roomId}/messages/{messageId}', auth: 'admin', summary: 'Delete an office chat message' },
  { method: 'POST', path: '/api/v1/crm-chat/rooms/{roomId}/read', auth: 'admin', summary: 'Mark an office chat room as read' }
];

export function routeIndex() {
  return endpoints.map(function (e) { return { method: e.method, path: e.path, auth: e.auth, summary: e.summary }; });
}

export function openApiSpec() {
  const paths = {};
  for (const e of endpoints) {
    const method = e.method.toLowerCase();
    const pathItem = paths[e.path] || {};
    const security = e.auth === 'admin' ? [{ bearerAuth: [] }] : (e.auth ? [{ bearerAuth: [] }] : []);
    pathItem[method] = { summary: e.summary, security: security, responses: { '200': { description: 'Success' } } };
    paths[e.path] = pathItem;
  }
  return {
    openapi: '3.1.0',
    info: { title: 'Dhankund API', version: '1.0.0', description: 'Shared Hono.js API on Cloudflare Workers. CRM admin panel + DSA user app both talk to this one API. Data in D1, files in R2, FCM for push.' },
    servers: [{ url: 'https://dhankund-api.nssite.workers.dev' }],
    components: { securitySchemes: { bearerAuth: { type: 'http', scheme: 'bearer', bearerFormat: 'JWT' } } },
    paths: paths
  };
}

export function docsHtml() {
  const rows = endpoints.map(function (e) {
    const authLabel = e.auth === 'admin' ? 'Admin JWT' : (e.auth ? 'JWT' : 'Public');
    return '<tr><td>' + e.method + '</td><td>' + e.path + '</td><td>' + authLabel + '</td><td>' + e.summary + '</td></tr>';
  }).join('');
  return '<!doctype html><html><head><meta charset="utf-8"><title>Dhankund API</title><style>body{font-family:system-ui,sans-serif;margin:2rem;background:#0f172a;color:#e2e8f0}table{border-collapse:collapse;width:100%}td,th{border:1px solid #334155;padding:.5rem;text-align:left}a{color:#7dd3fc}h1{color:#f8fafc}</style></head><body><h1>Dhankund API</h1><p>OpenAPI: <a href="/api/openapi.json">/api/openapi.json</a> &middot; Index: <a href="/api">/api</a></p><table><thead><tr><th>Method</th><th>Path</th><th>Auth</th><th>Description</th></tr></thead><tbody>' + rows + '</tbody></table></body></html>';
}
