CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  email TEXT UNIQUE,
  password_hash TEXT,
  role TEXT,
  name TEXT,
  mobile TEXT,
  kyc_completed INTEGER NOT NULL DEFAULT 0,
  bank_details_completed INTEGER NOT NULL DEFAULT 0,
  profile_completed INTEGER NOT NULL DEFAULT 0,
  profile_picture_url TEXT,
  fcm_token TEXT,
  kyc_pan TEXT,
  kyc_aadhaar TEXT,
  kyc_doc_url TEXT,
  bank_name TEXT,
  bank_account_holder TEXT,
  bank_account_number TEXT,
  bank_ifsc TEXT,
  bank_proof_url TEXT,
  gender TEXT,
  company TEXT,
  address TEXT,
  current_experience TEXT,
  total_experience TEXT,
  segment TEXT,
  profession TEXT,
  about TEXT,
  partner_name TEXT,
  partner_mobile TEXT,
  gumasta_url TEXT,
  id_card_url TEXT,
  manager_name TEXT,
  manager_mobile TEXT,
  area_manager_name TEXT,
  area_manager_mobile TEXT,
  nominee_name TEXT,
  office_address TEXT,
  alternate_mobile TEXT,
  dob TEXT,
  pan_number TEXT,
  company_address TEXT,
  custom_id TEXT,
  mpin_hash TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  designation TEXT,
  data TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS registrations (
  id TEXT PRIMARY KEY,
  uid TEXT,
  role TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  name TEXT,
  mobile TEXT,
  email TEXT,
  gender TEXT,
  company TEXT,
  address TEXT,
  current_experience TEXT,
  total_experience TEXT,
  segment TEXT,
  profession TEXT,
  about TEXT,
  partner_name TEXT,
  partner_mobile TEXT,
  gumasta_url TEXT,
  id_card_url TEXT,
  manager_name TEXT,
  manager_mobile TEXT,
  area_manager_name TEXT,
  area_manager_mobile TEXT,
  nominee_name TEXT,
  office_address TEXT,
  data TEXT,
  created_at TEXT
);

CREATE TABLE IF NOT EXISTS loan_applications (
  id TEXT PRIMARY KEY,
  lead_id TEXT,
  referral_id TEXT,
  referrer_id TEXT,
  referrer_name TEXT,
  loan_type TEXT,
  full_name TEXT,
  pan_number TEXT,
  aadhaar_number TEXT,
  mobile_number TEXT,
  email TEXT,
  loan_amount TEXT,
  salary TEXT,
  turnover TEXT,
  father_name TEXT,
  mother_name TEXT,
  marital_status TEXT,
  spouse_name TEXT,
  occupation TEXT,
  personal_email TEXT,
  official_email TEXT,
  current_address TEXT,
  office_address TEXT,
  ref1_name TEXT,
  ref1_mobile TEXT,
  ref1_address TEXT,
  ref2_name TEXT,
  ref2_mobile TEXT,
  ref2_address TEXT,
  applicant_documents TEXT,
  co_applicants TEXT,
  status TEXT NOT NULL DEFAULT 'Pending',
  login_company_name TEXT,
  bank_executive_name TEXT,
  is_multi_company_login INTEGER NOT NULL DEFAULT 0,
  additional_company_logins TEXT,
  gender TEXT,
  applicant_cibil INTEGER,
  salary_slip_3m_available TEXT,
  itr_3y_available TEXT,
  mode_of_salary TEXT,
  mode_of_income TEXT,
  financial_verifications TEXT,
  rejection_reason TEXT,
  submitted_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS referrals (
  id TEXT PRIMARY KEY,
  lead_id TEXT,
  referrer_id TEXT,
  friend_name TEXT,
  friend_mobile TEXT,
  friend_email TEXT,
  relationship TEXT,
  loan_type TEXT,
  estimated_amount TEXT,
  document_url TEXT,
  consent_given INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'Invited',
  rejection_reason TEXT,
  created_at TEXT
);

CREATE TABLE IF NOT EXISTS admin_posts (
  id TEXT PRIMARY KEY,
  uid TEXT,
  name TEXT,
  title TEXT,
  content TEXT,
  imageUrl TEXT,
  timestamp TEXT
);

CREATE TABLE IF NOT EXISTS news_feed (
  id TEXT PRIMARY KEY,
  uid TEXT,
  name TEXT,
  role TEXT,
  company TEXT,
  profilePictureUrl TEXT,
  mobile TEXT,
  content TEXT,
  imageUrl TEXT,
  likes TEXT,
  comments TEXT,
  timestamp TEXT
);

CREATE TABLE IF NOT EXISTS blog_categories (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT NOT NULL,
  language TEXT NOT NULL DEFAULT 'hi',
  created_at TEXT
);

CREATE TABLE IF NOT EXISTS blog_posts (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  slug TEXT NOT NULL,
  content TEXT,
  excerpt TEXT,
  cover_image TEXT,
  category_id TEXT,
  category_name TEXT,
  tags TEXT,
  language TEXT NOT NULL DEFAULT 'hi',
  status TEXT NOT NULL DEFAULT 'draft',
  author_name TEXT NOT NULL DEFAULT 'Dhankund Team',
  seo_title TEXT,
  seo_description TEXT,
  keywords TEXT,
  faqs TEXT,
  published_at TEXT,
  updated_at TEXT,
  views INTEGER NOT NULL DEFAULT 0,
  created_at TEXT
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_blog_posts_slug ON blog_posts (slug);
CREATE INDEX IF NOT EXISTS idx_blog_posts_status ON blog_posts (status, published_at);
CREATE INDEX IF NOT EXISTS idx_blog_posts_category ON blog_posts (category_id);

CREATE TABLE IF NOT EXISTS statuses (
  id TEXT PRIMARY KEY,
  uid TEXT,
  name TEXT,
  role TEXT,
  company TEXT,
  mobile TEXT,
  text TEXT,
  gradientIndex INTEGER,
  mediaUrl TEXT,
  mediaType TEXT,
  profilePictureUrl TEXT,
  timestamp TEXT
);

CREATE TABLE IF NOT EXISTS bank_policies (
  id TEXT PRIMARY KEY,
  bank_name TEXT,
  banker_name TEXT,
  banker_mobile TEXT,
  banker_official_email TEXT,
  banker_id_card_url TEXT,
  office_address TEXT,
  l1_manager_name TEXT,
  l1_manager_mobile TEXT,
  l2_manager_name TEXT,
  l2_manager_mobile TEXT,
  loan_type TEXT,
  product_type TEXT,
  vertical TEXT,
  segment TEXT,
  min_cibil INTEGER,
  min_income TEXT,
  min_ticket_size TEXT,
  max_ticket_size TEXT,
  ticket_size TEXT,
  max_loan_amount TEXT,
  ltv_ratio TEXT,
  ltv_on_plot TEXT,
  m_profile_allowed TEXT,
  max_allowed_bounces INTEGER,
  geo_radius TEXT,
  login_fee TEXT,
  interest_rate TEXT,
  processing_fee TEXT,
  special_features TEXT,
  tat_days TEXT,
  age_limit TEXT,
  foir_norms TEXT,
  existing_obligations TEXT,
  employment_stability TEXT,
  repayment_tenure TEXT,
  road_winding_property_funding TEXT,
  gram_panchayat_property_funding TEXT,
  notary_to_registry_funding TEXT,
  gram_panchayat_patta_funding TEXT,
  dron_patta_funding TEXT,
  highest_ticket_size_notary TEXT,
  high_tension_line_funding TEXT,
  without_diversion_property_funding TEXT,
  only_diversion_property_funding TEXT,
  akvn_property_funding TEXT,
  green_belt_property_funding TEXT,
  plot_purchase TEXT,
  plot_mortgage TEXT,
  income_assessment_programs TEXT,
  is_salary_slip_required TEXT,
  residence_ownership_type TEXT,
  business_ownership_type TEXT,
  is_gst_required TEXT,
  is_itr_required TEXT,
  is_udyam_required TEXT,
  is_current_account_required TEXT,
  bankings_considered TEXT,
  approved_pincodes TEXT,
  one_pager_policy_url TEXT,
  status TEXT NOT NULL DEFAULT 'approved',
  uploaded_by_uid TEXT,
  uploaded_by_name TEXT,
  uploaded_by_mobile TEXT,
  rejection_reason TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS banker_shared_files (
  id TEXT PRIMARY KEY,
  banker_id TEXT NOT NULL,
  banker_name TEXT,
  banker_email TEXT,
  banker_mobile TEXT,
  bank_name TEXT,
  lead_id TEXT NOT NULL,
  customer_name TEXT NOT NULL,
  customer_mobile TEXT NOT NULL,
  customer_email TEXT,
  loan_type TEXT NOT NULL,
  loan_amount REAL NOT NULL,
  cibil_score INTEGER,
  monthly_income REAL,
  employment_type TEXT,
  city TEXT,
  document_url TEXT,
  matched_policy_id TEXT,
  policy_notes TEXT,
  status TEXT NOT NULL DEFAULT 'New',
  banker_remarks TEXT,
  shared_by_uid TEXT,
  shared_by_name TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS broadcast_history (
  id TEXT PRIMARY KEY,
  audiences TEXT,
  send_whatsapp INTEGER NOT NULL DEFAULT 0,
  send_email INTEGER NOT NULL DEFAULT 0,
  send_push INTEGER NOT NULL DEFAULT 0,
  subject TEXT,
  message TEXT,
  recipient_count INTEGER NOT NULL DEFAULT 0,
  email_sent INTEGER NOT NULL DEFAULT 0,
  email_failed INTEGER NOT NULL DEFAULT 0,
  email_skipped INTEGER NOT NULL DEFAULT 0,
  push_sent INTEGER NOT NULL DEFAULT 0,
  timestamp TEXT
);

CREATE TABLE IF NOT EXISTS fcm_tokens (
  token TEXT PRIMARY KEY,
  user_id TEXT,
  platform TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_registrations_role ON registrations (role);
CREATE INDEX IF NOT EXISTS idx_registrations_uid ON registrations (uid);
CREATE INDEX IF NOT EXISTS idx_users_email ON users (email);
-- The lookups compare lower(email), lower(role) and lower(status), which a plain
-- column index cannot serve, so these expression indexes match the real queries.
CREATE INDEX IF NOT EXISTS idx_users_email_lower ON users (lower(email));
CREATE INDEX IF NOT EXISTS idx_users_role_lower ON users (lower(role));
CREATE INDEX IF NOT EXISTS idx_registrations_role_created ON registrations (lower(role), created_at);
CREATE INDEX IF NOT EXISTS idx_registrations_status_lower ON registrations (lower(status));
CREATE INDEX IF NOT EXISTS idx_fcm_tokens_user ON fcm_tokens (user_id);
CREATE INDEX IF NOT EXISTS idx_loans_submitted_at ON loan_applications (submitted_at);
CREATE INDEX IF NOT EXISTS idx_loans_email ON loan_applications (email);
CREATE INDEX IF NOT EXISTS idx_referrals_referrer ON referrals (referrer_id);

CREATE TABLE IF NOT EXISTS banners (
  id TEXT PRIMARY KEY,
  title TEXT,
  subtitle TEXT,
  color_hex TEXT,
  image_url TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT
);

CREATE TABLE IF NOT EXISTS password_reset_otps (
  email TEXT NOT NULL,
  otp TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS otp_rate_limits (
  email TEXT NOT NULL,
  requested_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS blocked_ips (
  ip TEXT PRIMARY KEY,
  block_type TEXT NOT NULL,
  reason TEXT,
  violation_count INTEGER DEFAULT 1,
  expires_at TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS ip_security_logs (
  id TEXT PRIMARY KEY,
  ip TEXT NOT NULL,
  email TEXT,
  user_agent TEXT,
  country TEXT,
  action TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_otp_rate_limits_email ON otp_rate_limits (email, requested_at);
CREATE INDEX IF NOT EXISTS idx_password_reset_otps_email ON password_reset_otps (email, expires_at);
CREATE INDEX IF NOT EXISTS idx_blocked_ips_ip ON blocked_ips(ip);
CREATE INDEX IF NOT EXISTS idx_ip_security_logs_ip ON ip_security_logs(ip);
CREATE INDEX IF NOT EXISTS idx_ip_security_logs_created ON ip_security_logs(created_at);

-- Keep one company email identity. Rename the legacy admin row before the seed
-- so existing databases move to info@dhankund.com too. If an info@ row already
-- exists the rename is skipped and the seed below is a no-op.
UPDATE users
SET email = 'info@dhankund.com', updated_at = CURRENT_TIMESTAMP
WHERE id = 'admin_dhankund'
  AND lower(email) <> 'info@dhankund.com'
  AND NOT EXISTS (SELECT 1 FROM users WHERE lower(email) = 'info@dhankund.com');

-- Seed CRM Admin User
-- The password_hash is left NULL on purpose: the login handler derives the
-- correct PBKDF2 hash from the ADMIN_PASSWORD worker secret on first login,
-- so the admin credentials always follow the GitHub Actions secrets. The
-- ON CONFLICT clause never overwrites an existing hash on redeploys.
INSERT INTO users (
  id, email, password_hash, role, name, 
  kyc_completed, bank_details_completed, profile_completed, 
  created_at, updated_at
) VALUES (
  'admin_dhankund', 
  'info@dhankund.com',
  NULL, 
  'admin', 
  'Dhankund Admin', 
  1, 1, 1, 
  CURRENT_TIMESTAMP, 
  CURRENT_TIMESTAMP
) ON CONFLICT(email) DO NOTHING;

-- Seed CRM Staff Users (role = 'staff', no lead delete permissions; full Office Chat & Group access).
-- Passwords are NEVER stored in this public repo: password_hash stays NULL and is
-- derived on first login from the CRM_STAFF_DEFAULT_PASSWORD worker secret.
INSERT INTO users (
  id, email, password_hash, role, name,
  kyc_completed, bank_details_completed, profile_completed,
  designation, data, created_at, updated_at
) VALUES
  ('staff_mayank', 'mayank@dhankund.com', NULL, 'staff', 'Mayank', 1, 1, 1, 'Operations Head', '{"seededCrmStaff":true}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  ('staff_anil',   'anil@dhankund.com',   NULL, 'staff', 'Anil',   1, 1, 1, 'Customer Support Manager', '{"seededCrmStaff":true}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  ('staff_pawan',  'pawan@dhankund.com',  NULL, 'staff', 'Pawan',  1, 1, 1, 'Marketing / Business Development Manager', '{"seededCrmStaff":true}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  ('staff_divya',  'divya@dhankund.com',  NULL, 'staff', 'Divya',  1, 1, 1, 'Telecalling / Relationship Manager', '{"seededCrmStaff":true}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP),
  ('staff_preeti', 'preeti@dhankund.com', NULL, 'staff', 'Preeti', 1, 1, 1, 'Telecalling / Relationship Manager', '{"seededCrmStaff":true}', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)
ON CONFLICT(email) DO NOTHING;

-- Backfill default designations for the 5 CRM staff ONLY when currently blank (never overwrite live values)
UPDATE users SET designation = 'Operations Head', updated_at = CURRENT_TIMESTAMP
WHERE id = 'staff_mayank' AND (designation IS NULL OR trim(designation) = '');
UPDATE users SET designation = 'Customer Support Manager', updated_at = CURRENT_TIMESTAMP
WHERE id = 'staff_anil' AND (designation IS NULL OR trim(designation) = '');
UPDATE users SET designation = 'Marketing / Business Development Manager', updated_at = CURRENT_TIMESTAMP
WHERE id = 'staff_pawan' AND (designation IS NULL OR trim(designation) = '');
UPDATE users SET designation = 'Telecalling / Relationship Manager', updated_at = CURRENT_TIMESTAMP
WHERE id = 'staff_divya' AND (designation IS NULL OR trim(designation) = '');
UPDATE users SET designation = 'Telecalling / Relationship Manager', updated_at = CURRENT_TIMESTAMP
WHERE id = 'staff_preeti' AND (designation IS NULL OR trim(designation) = '');

CREATE TABLE IF NOT EXISTS blog_admin_otps (
  mobile TEXT NOT NULL,
  otp TEXT NOT NULL,
  expires_at TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_blog_admin_otps_mobile ON blog_admin_otps(mobile);

-- Seed Initial Blog Categories for Dhankund Loan Services
INSERT OR IGNORE INTO blog_categories (id, name, slug, language, created_at) VALUES
  ('cat_personal_loan', 'पर्सनल लोन (Personal Loan)', 'personal-loan', 'hi', CURRENT_TIMESTAMP),
  ('cat_home_loan', 'होम लोन (Home Loan)', 'home-loan', 'hi', CURRENT_TIMESTAMP),
  ('cat_business_loan', 'बिजनेस लोन (Business Loan)', 'business-loan', 'hi', CURRENT_TIMESTAMP),
  ('cat_lap', 'लोन अगेंस्ट प्रॉपर्टी (LAP)', 'loan-against-property', 'hi', CURRENT_TIMESTAMP),
  ('cat_cibil_tips', 'सिबिल स्कोर गाइड (CIBIL Tips)', 'cibil-score-guide', 'hi', CURRENT_TIMESTAMP),
  ('cat_dsa_guide', 'DSA पार्टनर गाइड (DSA Guide)', 'dsa-guide', 'hi', CURRENT_TIMESTAMP);

CREATE TABLE IF NOT EXISTS insurance_applications (
  id TEXT PRIMARY KEY,
  insurance_type TEXT,
  name TEXT,
  dob TEXT,
  mobile_number TEXT,
  email TEXT,
  address TEXT,
  yearly_income TEXT,
  dependents TEXT,
  occupation TEXT,
  status TEXT DEFAULT 'Pending',
  user_id TEXT,
  created_at TEXT,
  updated_at TEXT
);

-- ============================================================
-- WhatsApp Cloud API (CRM messaging, templates, broadcasts)
-- Additive only: no existing table is altered.
-- Tables first, then columns, then indexes (see worker/whatsapp_schema.js).
-- ============================================================
CREATE TABLE IF NOT EXISTS wa_contacts (
  id TEXT PRIMARY KEY,
  phone_e164 TEXT NOT NULL UNIQUE,
  name TEXT,
  profile_name TEXT,
  source TEXT,
  registration_id TEXT,
  loan_id TEXT,
  referral_id TEXT,
  opt_in_status TEXT NOT NULL DEFAULT 'unknown',
  opt_in_at TEXT,
  opt_out_at TEXT,
  opt_in_source TEXT,
  tags TEXT,
  notes TEXT,
  last_inbound_at TEXT,
  last_outbound_at TEXT,
  window_expires_at TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS wa_messages (
  id TEXT PRIMARY KEY,
  wa_message_id TEXT UNIQUE,
  phone_e164 TEXT NOT NULL,
  direction TEXT NOT NULL,
  type TEXT NOT NULL,
  kind TEXT,
  template_name TEXT,
  template_lang TEXT,
  body TEXT,
  caption TEXT,
  media_id TEXT,
  media_mime TEXT,
  media_r2_key TEXT,
  media_size INTEGER,
  media_filename TEXT,
  media_sha256 TEXT,
  media_animated INTEGER,
  voice INTEGER,
  latitude REAL,
  longitude REAL,
  location_name TEXT,
  location_address TEXT,
  location_url TEXT,
  interactive_id TEXT,
  interactive_title TEXT,
  flow_token TEXT,
  flow_response TEXT,
  reaction_emoji TEXT,
  reaction_to TEXT,
  system_type TEXT,
  system_new_wa_id TEXT,
  system_body TEXT,
  contacts_json TEXT,
  order_json TEXT,
  poll_json TEXT,
  referral_json TEXT,
  forwarded INTEGER,
  phone_number_id TEXT,
  conversation_category TEXT,
  pricing_category TEXT,
  status TEXT,
  error_code TEXT,
  error_title TEXT,
  error_message TEXT,
  reply_to TEXT,
  broadcast_id TEXT,
  sent_by TEXT,
  payload_hash TEXT,
  edited_at TEXT,
  sent_at TEXT,
  delivered_at TEXT,
  read_at TEXT,
  created_at TEXT,
  raw_json TEXT
);

CREATE TABLE IF NOT EXISTS wa_templates (
  id TEXT PRIMARY KEY,
  remote_id TEXT,
  name TEXT NOT NULL,
  language TEXT NOT NULL,
  category TEXT,
  status TEXT,
  components_json TEXT,
  quality TEXT,
  rejected_reason TEXT,
  synced_at TEXT,
  created_at TEXT,
  updated_at TEXT,
  UNIQUE (name, language)
);

CREATE TABLE IF NOT EXISTS wa_broadcasts (
  id TEXT PRIMARY KEY,
  name TEXT,
  template_name TEXT,
  template_lang TEXT,
  audience_json TEXT,
  total INTEGER NOT NULL DEFAULT 0,
  sent INTEGER NOT NULL DEFAULT 0,
  delivered INTEGER NOT NULL DEFAULT 0,
  read INTEGER NOT NULL DEFAULT 0,
  failed INTEGER NOT NULL DEFAULT 0,
  skipped INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'queued',
  created_by TEXT,
  created_at TEXT,
  started_at TEXT,
  finished_at TEXT,
  last_error TEXT
);

CREATE TABLE IF NOT EXISTS wa_broadcast_recipients (
  id TEXT PRIMARY KEY,
  broadcast_id TEXT NOT NULL,
  phone_e164 TEXT NOT NULL,
  name TEXT,
  source TEXT,
  status TEXT NOT NULL DEFAULT 'queued',
  wa_message_id TEXT,
  error_code TEXT,
  error_message TEXT,
  attempts INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT,
  UNIQUE (broadcast_id, phone_e164)
);

CREATE TABLE IF NOT EXISTS wa_webhook_events (
  id TEXT PRIMARY KEY,
  event_id TEXT NOT NULL UNIQUE,
  kind TEXT,
  payload_json TEXT,
  processed_at TEXT
);

CREATE TABLE IF NOT EXISTS wa_settings (
  key TEXT PRIMARY KEY,
  value TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS wa_alerts (
  id TEXT PRIMARY KEY,
  kind TEXT,
  title TEXT,
  body TEXT,
  payload_json TEXT,
  created_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_wa_messages_phone ON wa_messages (phone_e164, created_at);
CREATE INDEX IF NOT EXISTS idx_wa_messages_status ON wa_messages (status);
CREATE INDEX IF NOT EXISTS idx_wa_messages_broadcast ON wa_messages (broadcast_id);
CREATE INDEX IF NOT EXISTS idx_wa_messages_kind ON wa_messages (kind);
CREATE INDEX IF NOT EXISTS idx_wa_messages_unread ON wa_messages (phone_e164, direction, read_at);
CREATE INDEX IF NOT EXISTS idx_wa_contacts_optin ON wa_contacts (opt_in_status);
CREATE INDEX IF NOT EXISTS idx_wa_contacts_updated ON wa_contacts (updated_at);
CREATE INDEX IF NOT EXISTS idx_wa_templates_name ON wa_templates (name, language);
CREATE INDEX IF NOT EXISTS idx_wa_recipients_broadcast ON wa_broadcast_recipients (broadcast_id, status);
CREATE INDEX IF NOT EXISTS idx_wa_broadcasts_status ON wa_broadcasts (status, created_at);

-- ============================================================
-- CRM Daily Leads (quick intake, attachments, call recordings, one-click loan conversion)
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS daily_leads (
  id TEXT PRIMARY KEY,
  lead_id TEXT,
  name TEXT NOT NULL,
  mobile_no TEXT NOT NULL,
  alternate_mobile_no TEXT,
  loan_amount TEXT,
  loan_type TEXT,
  referred_by TEXT,
  description TEXT,
  next_followup_at TEXT,
  status TEXT NOT NULL DEFAULT 'New',
  attachments_json TEXT,
  converted_loan_id TEXT,
  converted_at TEXT,
  created_by TEXT,
  created_by_name TEXT,
  assigned_to TEXT,
  assigned_to_name TEXT,
  assigned_at TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_daily_leads_status ON daily_leads (status);
CREATE INDEX IF NOT EXISTS idx_daily_leads_followup ON daily_leads (next_followup_at);
CREATE INDEX IF NOT EXISTS idx_daily_leads_created ON daily_leads (created_at);
CREATE INDEX IF NOT EXISTS idx_daily_leads_mobile ON daily_leads (mobile_no);
CREATE INDEX IF NOT EXISTS idx_daily_leads_assigned ON daily_leads (assigned_to);

-- ============================================================
-- CRM Internal Office Chat (WhatsApp-style, strictly CRM admin/staff only)
-- Completely isolated from external WhatsApp Cloud API (wa_*) tables.
-- ============================================================
CREATE TABLE IF NOT EXISTS crm_chat_rooms (
  id TEXT PRIMARY KEY,
  type TEXT NOT NULL DEFAULT 'direct',
  name TEXT,
  description TEXT,
  avatar_url TEXT,
  direct_key TEXT UNIQUE,
  created_by TEXT,
  last_message_text TEXT,
  last_message_at TEXT,
  last_message_by TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE TABLE IF NOT EXISTS crm_chat_members (
  room_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'member',
  joined_at TEXT,
  last_read_at TEXT,
  muted INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (room_id, user_id)
);

CREATE TABLE IF NOT EXISTS crm_chat_messages (
  id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL,
  sender_id TEXT NOT NULL,
  sender_name TEXT,
  type TEXT NOT NULL DEFAULT 'text',
  body TEXT,
  attachment_url TEXT,
  attachment_name TEXT,
  attachment_mime TEXT,
  attachment_size INTEGER,
  reply_to_id TEXT,
  reactions_json TEXT,
  deleted_at TEXT,
  created_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_crm_chat_rooms_updated ON crm_chat_rooms (last_message_at);
CREATE INDEX IF NOT EXISTS idx_crm_chat_members_user ON crm_chat_members (user_id, room_id);
CREATE INDEX IF NOT EXISTS idx_crm_chat_messages_room ON crm_chat_messages (room_id, created_at);

-- ============================================================
-- CRM Employee Targets (Primary Admin assigns targets to CRM staff;
-- live progress is computed against assigned Daily Leads & conversions)
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS employee_targets (
  id TEXT PRIMARY KEY,
  employee_id TEXT NOT NULL,
  employee_name TEXT,
  employee_email TEXT,
  period_type TEXT NOT NULL DEFAULT 'monthly',
  period_label TEXT,
  start_date TEXT NOT NULL,
  end_date TEXT NOT NULL,
  target_calls INTEGER NOT NULL DEFAULT 0,
  target_leads INTEGER NOT NULL DEFAULT 0,
  target_conversions INTEGER NOT NULL DEFAULT 0,
  target_loan_amount REAL NOT NULL DEFAULT 0,
  target_salary REAL NOT NULL DEFAULT 0,
  notes TEXT,
  status TEXT NOT NULL DEFAULT 'active',
  assigned_by TEXT,
  assigned_by_email TEXT,
  created_at TEXT,
  updated_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_employee_targets_employee ON employee_targets (employee_id, start_date, end_date);
CREATE INDEX IF NOT EXISTS idx_employee_targets_period ON employee_targets (period_type, status);

-- ============================================================
-- Automated Mobile App Notifications (KYC/Bank & Banker Policy Reminders)
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS user_notifications (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  category TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  action_route TEXT,
  is_read INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_user_notifications_user ON user_notifications (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_user_notifications_unread ON user_notifications (user_id, is_read);

CREATE TABLE IF NOT EXISTS auto_notification_log (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  category TEXT NOT NULL,
  channel TEXT NOT NULL,
  sent_at TEXT NOT NULL,
  status TEXT NOT NULL,
  error_message TEXT
);

CREATE INDEX IF NOT EXISTS idx_auto_notif_log_lookup ON auto_notification_log (user_id, category, sent_at DESC);

CREATE TABLE IF NOT EXISTS auto_notification_settings (
  key TEXT PRIMARY KEY,
  value TEXT,
  updated_at TEXT
);

-- ============================================================
-- Bank & NBFC Code List (CRM <-> Mobile App) + Home Promo Video
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS bank_codes (
  id TEXT PRIMARY KEY,
  bank_name TEXT NOT NULL,
  code TEXT NOT NULL,
  product_type TEXT,
  branch_city TEXT,
  rm_name TEXT,
  rm_mobile TEXT,
  remarks TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  display_order INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_bank_codes_active ON bank_codes (is_active, display_order, bank_name);

CREATE TABLE IF NOT EXISTS app_promo_videos (
  id TEXT PRIMARY KEY,
  title TEXT,
  subtitle TEXT,
  video_url TEXT NOT NULL,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_app_promo_videos_active ON app_promo_videos (is_active, updated_at DESC);

-- ============================================================
-- CRM Attendance, Leaves (1 Paid Sick Leave / Month), Salary Setup & Slips
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS employee_attendance (
  id TEXT PRIMARY KEY,
  employee_id TEXT NOT NULL,
  employee_name TEXT,
  employee_email TEXT,
  employee_role TEXT,
  attendance_date TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'present',
  check_in_at TEXT,
  check_out_at TEXT,
  notes TEXT,
  marked_by TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (employee_id, attendance_date)
);

CREATE INDEX IF NOT EXISTS idx_emp_attendance_date ON employee_attendance (attendance_date DESC);
CREATE INDEX IF NOT EXISTS idx_emp_attendance_emp_date ON employee_attendance (employee_id, attendance_date DESC);

CREATE TABLE IF NOT EXISTS employee_leaves (
  id TEXT PRIMARY KEY,
  employee_id TEXT NOT NULL,
  employee_name TEXT,
  employee_email TEXT,
  employee_role TEXT,
  leave_type TEXT NOT NULL DEFAULT 'paid_sick',
  is_paid INTEGER NOT NULL DEFAULT 1,
  start_date TEXT NOT NULL,
  end_date TEXT NOT NULL,
  days_count REAL NOT NULL DEFAULT 1,
  reason TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  reviewed_by TEXT,
  reviewed_by_email TEXT,
  reviewed_at TEXT,
  review_remarks TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_emp_leaves_emp ON employee_leaves (employee_id, start_date DESC);
CREATE INDEX IF NOT EXISTS idx_emp_leaves_status ON employee_leaves (status, created_at DESC);

CREATE TABLE IF NOT EXISTS employee_attendance_regularizations (
  id TEXT PRIMARY KEY,
  employee_id TEXT NOT NULL,
  employee_name TEXT,
  employee_email TEXT,
  employee_role TEXT,
  attendance_date TEXT NOT NULL,
  requested_status TEXT NOT NULL DEFAULT 'present',
  requested_check_in TEXT,
  requested_check_out TEXT,
  reason TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  reviewed_by TEXT,
  reviewed_by_email TEXT,
  reviewed_at TEXT,
  review_remarks TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_emp_att_reg_emp ON employee_attendance_regularizations (employee_id, attendance_date DESC);
CREATE INDEX IF NOT EXISTS idx_emp_att_reg_status ON employee_attendance_regularizations (status, created_at DESC);

CREATE TABLE IF NOT EXISTS employee_salary_profiles (
  employee_id TEXT PRIMARY KEY,
  employee_name TEXT,
  employee_email TEXT,
  employee_code TEXT,
  designation TEXT,
  incentive_category TEXT,
  basic_salary REAL NOT NULL DEFAULT 0,
  hra REAL NOT NULL DEFAULT 0,
  other_allowance REAL NOT NULL DEFAULT 0,
  fixed_deductions REAL NOT NULL DEFAULT 0,
  date_of_joining TEXT,
  bank_name TEXT,
  bank_account_number TEXT,
  bank_ifsc TEXT,
  pan_number TEXT,
  updated_by TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS employee_incentive_structures (
  category TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  subtitle TEXT,
  loan_scope TEXT,
  min_target_amount REAL NOT NULL DEFAULT 0,
  bumper_incentive REAL NOT NULL DEFAULT 3000,
  unsecured_rate_pct REAL NOT NULL DEFAULT 0,
  secured_rate_pct REAL NOT NULL DEFAULT 0,
  require_both_secured_unsecured INTEGER NOT NULL DEFAULT 0,
  poster_image_url TEXT,
  notes TEXT,
  updated_by TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

INSERT OR IGNORE INTO employee_incentive_structures (
  category, title, subtitle, loan_scope, min_target_amount, bumper_incentive,
  unsecured_rate_pct, secured_rate_pct, require_both_secured_unsecured,
  poster_image_url, notes, created_at, updated_at
) VALUES
  (
    'operations_head',
    'Operations Head — Whole Branch Disbursement',
    'Whole Branch Disbursement Incentive Structure (PL, BL, HL, LAP)',
    'PL, BL, HL, LAP (Unsecured & Secured Both)',
    40000000, 3000, 0.35, 0.10, 1, NULL,
    'Minimum Target ₹4 Crore (PL, BL, HL, LAP — Unsecured & Secured Loans dono se). ₹4 Cr+ par Salary Justify + ₹3,000 Bumper Incentive. ₹4 Cr ke upar Unsecured Business par flat 0.35% aur Secured Business par flat 0.10% incentive.',
    CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
  ),
  (
    'telecaller',
    'Telecalling Team — Direct Lead Disbursement',
    'Telecaller Direct Lead Disbursement Incentive Structure (PL & BL)',
    'Personal Loan & Business Loan (Unsecured Only)',
    1500000, 3000, 0.70, 0, 0, NULL,
    'Minimum Target ₹15 Lakh (Personal Loan & Business Loan — Unsecured Loan se hi). ₹15 Lakh+ par Salary Justify + ₹3,000 Bumper Incentive. ₹15 Lakh ke upar flat 0.70% unlimited incentive.',
    CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
  ),
  (
    'marketing_support',
    'Marketing & Customer Support Managers',
    'Marketing & Customer Support Managers Incentive Structure (HL & Mortgage)',
    'Home Loan & Mortgage Loan / LAP (Secured Only)',
    5000000, 3000, 0, 0.20, 0, NULL,
    'Minimum Target ₹50 Lakh (Home Loan & Mortgage Loan — Secured Loan se hi). ₹50 Lakh+ par Salary Justify + ₹3,000 Bumper Incentive. ₹50 Lakh ke upar flat 0.20% unlimited incentive.',
    CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
  );

CREATE TABLE IF NOT EXISTS employee_salary_slips (
  id TEXT PRIMARY KEY,
  employee_id TEXT NOT NULL,
  employee_name TEXT,
  employee_email TEXT,
  employee_code TEXT,
  designation TEXT,
  incentive_category TEXT,
  date_of_joining TEXT,
  year INTEGER NOT NULL,
  month INTEGER NOT NULL,
  period_label TEXT,
  basic_salary REAL NOT NULL DEFAULT 0,
  hra REAL NOT NULL DEFAULT 0,
  other_allowance REAL NOT NULL DEFAULT 0,
  fixed_deductions REAL NOT NULL DEFAULT 0,
  total_days_in_month INTEGER NOT NULL DEFAULT 30,
  eligible_days INTEGER NOT NULL DEFAULT 30,
  present_days REAL NOT NULL DEFAULT 0,
  half_days INTEGER NOT NULL DEFAULT 0,
  weekly_off_days INTEGER NOT NULL DEFAULT 0,
  paid_sick_leave_days REAL NOT NULL DEFAULT 0,
  unpaid_leave_days REAL NOT NULL DEFAULT 0,
  absent_days REAL NOT NULL DEFAULT 0,
  payable_days REAL NOT NULL DEFAULT 0,
  per_day_salary REAL NOT NULL DEFAULT 0,
  gross_salary REAL NOT NULL DEFAULT 0,
  attendance_deduction REAL NOT NULL DEFAULT 0,
  total_deductions REAL NOT NULL DEFAULT 0,
  unsecured_disbursement REAL NOT NULL DEFAULT 0,
  secured_disbursement REAL NOT NULL DEFAULT 0,
  total_disbursement REAL NOT NULL DEFAULT 0,
  incentive_min_target REAL NOT NULL DEFAULT 0,
  salary_justified INTEGER NOT NULL DEFAULT 0,
  bumper_incentive REAL NOT NULL DEFAULT 0,
  extra_unsecured_disbursement REAL NOT NULL DEFAULT 0,
  extra_secured_disbursement REAL NOT NULL DEFAULT 0,
  extra_incentive REAL NOT NULL DEFAULT 0,
  total_incentive REAL NOT NULL DEFAULT 0,
  incentive_breakdown_json TEXT,
  net_salary REAL NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'generated',
  notes TEXT,
  generated_by TEXT,
  generated_by_email TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (employee_id, year, month)
);

CREATE INDEX IF NOT EXISTS idx_salary_slips_period ON employee_salary_slips (year DESC, month DESC);
CREATE INDEX IF NOT EXISTS idx_salary_slips_emp ON employee_salary_slips (employee_id, year DESC, month DESC);

-- ============================================================
-- Official Website Career Job Applications
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS career_applications (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  mobile TEXT NOT NULL,
  email TEXT NOT NULL,
  city TEXT,
  position TEXT NOT NULL,
  experience TEXT,
  current_ctc TEXT,
  expected_ctc TEXT,
  notice_period TEXT,
  resume_url TEXT,
  resume_filename TEXT,
  cover_note TEXT,
  status TEXT NOT NULL DEFAULT 'New',
  remarks TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_career_apps_created ON career_applications (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_career_apps_status ON career_applications (status);

-- ============================================================
-- CRM Global Settings (e.g. Daily Leads First-Time Greeting Link)
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS crm_settings (
  key TEXT PRIMARY KEY,
  value TEXT,
  updated_by TEXT,
  updated_at TEXT
);

-- ============================================================
-- Work From Home (WFH) Job & Partner Portal
-- Additive only: no existing table is altered destructively.
-- ============================================================
CREATE TABLE IF NOT EXISTS wfh_profiles (
  user_id TEXT PRIMARY KEY,
  work_mode TEXT NOT NULL DEFAULT 'job',
  wfh_code TEXT NOT NULL UNIQUE,
  city TEXT,
  state TEXT,
  pincode TEXT,
  qualification TEXT,
  photo_url TEXT,
  designation TEXT,
  status TEXT NOT NULL DEFAULT 'active',
  joined_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_wfh_profiles_mode ON wfh_profiles (work_mode, joined_at DESC);

CREATE TABLE IF NOT EXISTS wfh_attendance (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  attendance_date TEXT NOT NULL,
  check_in_at TEXT,
  check_out_at TEXT,
  status TEXT NOT NULL DEFAULT 'present',
  work_summary TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  UNIQUE (user_id, attendance_date)
);

CREATE INDEX IF NOT EXISTS idx_wfh_attendance_user_date ON wfh_attendance (user_id, attendance_date DESC);

CREATE TABLE IF NOT EXISTS wfh_leads (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  lead_name TEXT NOT NULL,
  mobile_no TEXT NOT NULL,
  city TEXT,
  loan_type TEXT NOT NULL DEFAULT 'Personal Loan',
  loan_amount TEXT,
  source TEXT DEFAULT 'Local Area',
  status TEXT NOT NULL DEFAULT 'New',
  next_followup_at TEXT,
  notes TEXT,
  referred_referral_id TEXT,
  referred_lead_id TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_wfh_leads_user_created ON wfh_leads (user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_wfh_leads_status ON wfh_leads (user_id, status);

-- ============================================================
-- CRM CIBIL PDF Analysis & Complete Excel (.xlsx) Export
-- Additive only: no existing table is altered.
-- ============================================================
CREATE TABLE IF NOT EXISTS cibil_analyses (
  id TEXT PRIMARY KEY,
  applicant_name TEXT,
  pan_number TEXT,
  dob TEXT,
  gender TEXT,
  mobile TEXT,
  email TEXT,
  cibil_score INTEGER,
  control_number TEXT,
  report_date TEXT,
  bureau_name TEXT DEFAULT 'TransUnion CIBIL',
  file_name TEXT,
  pdf_r2_key TEXT,
  loan_application_id TEXT,
  total_accounts INTEGER NOT NULL DEFAULT 0,
  active_accounts INTEGER NOT NULL DEFAULT 0,
  closed_accounts INTEGER NOT NULL DEFAULT 0,
  total_sanctioned REAL NOT NULL DEFAULT 0,
  total_current_balance REAL NOT NULL DEFAULT 0,
  total_active_emi REAL NOT NULL DEFAULT 0,
  total_overdue REAL NOT NULL DEFAULT 0,
  total_writeoff REAL NOT NULL DEFAULT 0,
  total_settlement REAL NOT NULL DEFAULT 0,
  summary_json TEXT,
  accounts_json TEXT,
  enquiries_json TEXT,
  extraction_engine TEXT,
  analyzed_by_uid TEXT,
  analyzed_by_name TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_cibil_analyses_created ON cibil_analyses (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_cibil_analyses_loan ON cibil_analyses (loan_application_id);
