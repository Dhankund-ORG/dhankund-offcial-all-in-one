// File-key policy for the shared R2 bucket.
//
// The bucket holds two very different kinds of object:
//   - public content: blog images, banners, bank policy PDFs, profile pictures
//   - private documents: KYC, loan papers, banker IDs, bank proofs
//
// Anything under a public prefix can be fetched without a session (the website
// and the apps load those with a plain <img>/Image.network). Everything else
// needs a Bearer token or a short-lived signed URL.

export const MAX_UPLOAD_BYTES = 25 * 1024 * 1024; // 25 MB

export const PUBLIC_DOWNLOAD_PREFIXES = [
  'blog/',
  'banners/',
  'app_videos/',
  'bank_policies/',
  'admin_posts_images/',
  'news_feed_images/',
  'profile_pictures/',
  'status_media/',
];

// Legacy policy PDFs were uploaded at the bucket root as one_pager_<ts>_<name>.
export const PUBLIC_DOWNLOAD_FILE_PREFIXES = ['one_pager_'];

// Internal CRM prefixes that must NEVER be accessible to non-admin/non-staff users.
export const ADMIN_ONLY_DOWNLOAD_PREFIXES = [
  'daily_leads/',
  'crm_chat/',
  'career_resumes/',
  'cibil_reports/',
  'incentive_posters/',
];

const BLOCKED_CONTENT_TYPES = new Set([
  'text/html',
  'application/xhtml+xml',
  'image/svg+xml',
  'application/javascript',
  'text/javascript',
  'application/x-javascript',
]);

const ALLOWED_CONTENT_TYPE_PREFIXES = [
  'image/',
  'audio/',
  'video/',
  'application/pdf',
  'application/msword',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument',
  'application/octet-stream',
  'text/plain',
  'text/csv',
];

const EXTENSION_CONTENT_TYPES = {
  png: 'image/png',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  gif: 'image/gif',
  webp: 'image/webp',
  pdf: 'application/pdf',
  doc: 'application/msword',
  docx: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  xls: 'application/vnd.ms-excel',
  xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  csv: 'text/csv',
  txt: 'text/plain',
  mp3: 'audio/mpeg',
  wav: 'audio/wav',
  m4a: 'audio/mp4',
  aac: 'audio/aac',
  ogg: 'audio/ogg',
  opus: 'audio/opus',
  amr: 'audio/amr',
  webm: 'audio/webm',
  mp4: 'video/mp4',
  mov: 'video/quicktime',
  m4v: 'video/x-m4v',
};

// Flutter uploads send application/octet-stream for every file. Without this the
// browser would refuse to render a banner or a blog image with nosniff enabled.
export function inferContentType(key, provided) {
  const ct = String(provided || '').split(';')[0].trim().toLowerCase();
  if (ct && ct !== 'application/octet-stream') return ct;
  const normalized = normalizeFileKey(key);
  const parts = normalized.split('.');
  const ext = parts.length > 1 ? parts.pop().toLowerCase() : '';
  if (ext === 'webm' && normalized.startsWith('app_videos/')) {
    return 'video/webm';
  }
  return EXTENSION_CONTENT_TYPES[ext] || 'application/octet-stream';
}

export function normalizeFileKey(raw) {
  return String(raw == null ? '' : raw).trim().replace(/^\/+/, '');
}

export function isSafeFileKey(key) {
  const k = normalizeFileKey(key);
  if (!k) return false;
  if (k.length > 512) return false;
  if (k.includes('..')) return false;
  if (k.includes('\\')) return false;
  // eslint-disable-next-line no-control-regex
  if (/[\u0000-\u001f\u007f]/.test(k)) return false;
  return true;
}

export function isPublicDownloadKey(key) {
  const k = normalizeFileKey(key);
  if (!k) return false;
  if (PUBLIC_DOWNLOAD_PREFIXES.some(function (prefix) { return k.startsWith(prefix); })) return true;
  return PUBLIC_DOWNLOAD_FILE_PREFIXES.some(function (prefix) { return k.startsWith(prefix); });
}

export function isAdminOnlyDownloadKey(key) {
  const k = normalizeFileKey(key);
  if (!k) return false;
  return ADMIN_ONLY_DOWNLOAD_PREFIXES.some(function (prefix) { return k.startsWith(prefix); });
}

export function isAllowedContentType(contentType) {
  const ct = String(contentType || '').split(';')[0].trim().toLowerCase();
  if (!ct) return true;
  if (BLOCKED_CONTENT_TYPES.has(ct)) return false;
  return ALLOWED_CONTENT_TYPE_PREFIXES.some(function (prefix) {
    return ct === prefix || ct.startsWith(prefix);
  });
}

// Prefixes a normal (non-admin) app user may write to. Admin/staff may write any
// safe key; everyone else is limited to their own profile, status and KYC files
// so they cannot overwrite a banner, a blog image or a published policy PDF.
export const USER_UPLOAD_PREFIXES = [
  'profile_pictures/',
  'status_media/',
  'news_feed_images/',
  'bank_policies/',
  'banker_ids/',
  'dsa_gumasta/',
  'referrals/documents/',
  'kyc_documents/',
  'bank_proofs/',
];

export function isAllowedUploadKey(key, isAdmin) {
  const k = normalizeFileKey(key);
  if (!isSafeFileKey(k)) return false;
  if (isAdmin) return true;
  return USER_UPLOAD_PREFIXES.some(function (prefix) { return k.startsWith(prefix); });
}
