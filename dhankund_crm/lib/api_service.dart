import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, [this.statusCode]);
  @override
  String toString() => message;
}

class ApiClient {
  static const String primaryAdminEmail = 'dhankundloans@gmail.com';
  static String baseUrl = '';
  static String? token;
  static String? refreshToken;
  static String? currentUserId;
  static String? currentUserRole;
  static String? currentUserEmail;
  static String? currentUserName;
  static String? currentUserMobile;
  static Future<bool>? _refreshInFlight;

  /// Only the main administrator (dhankundloans@gmail.com) may see or perform
  /// destructive lead/record deletions across the CRM.
  static bool get isPrimaryAdmin =>
      (currentUserRole ?? '').trim().toLowerCase() == 'admin' &&
      (currentUserEmail ?? '').trim().toLowerCase() == primaryAdminEmail;

  /// True for any Administrator account (role == 'admin'), false for CRM staff.
  static bool get isAdmin =>
      (currentUserRole ?? '').trim().toLowerCase() == 'admin' || isPrimaryAdmin;

  /// Called when the refresh token is rejected and the stored session is no
  /// longer usable. The app shell uses it to send the user back to login.
  static void Function()? onSessionExpired;

  static void init() {
    var url = (dotenv.env['API_BASE_URL'] ?? dotenv.env['CLOUDFLARE_API_BASE_URL'] ?? '').trim();
    if (url.isEmpty) {
      // The API is always the shared worker, never the page's own origin. On the web
      // build Uri.base.origin is crm.dhankund.com, so every request went to the wrong
      // host, 404'd, and the login screen could only say "Login failed".
      url = 'https://api.dhankund.com';
    }
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    baseUrl = url;
  }

  /// Resolves a stored media/document path (full URL, `/api/v1/download/...`,
  /// or bare R2 key like `banners/123.png`) into a full URL against [baseUrl].
  static String? resolveMediaUrl(dynamic raw) {
    if (raw == null) return null;
    final trimmed = raw.toString().trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/api/v1/download/')) {
      return '$baseUrl$trimmed';
    }
    if (trimmed.startsWith('api/v1/download/')) {
      return '$baseUrl/$trimmed';
    }
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/api/v1/download/${Uri.encodeComponent(trimmed)}';
  }

  static Future<void> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString('crm_session_token');
      refreshToken = prefs.getString('crm_session_refresh_token');
      currentUserId = prefs.getString('crm_session_uid');
      currentUserRole = prefs.getString('crm_session_role');
      currentUserEmail = prefs.getString('crm_session_email');
      currentUserName = prefs.getString('crm_session_name');
      currentUserMobile = prefs.getString('crm_session_mobile');
    } catch (_) {}
  }

  static Future<void> saveSession(
    String t,
    String uid,
    String role, {
    String? rt,
    String? email,
    String? name,
    String? mobile,
  }) async {
    token = t;
    if (rt != null) refreshToken = rt;
    currentUserId = uid;
    currentUserRole = role;
    if (email != null) currentUserEmail = email;
    if (name != null) currentUserName = name;
    if (mobile != null) currentUserMobile = mobile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('crm_session_token', t);
      if (rt != null) {
        await prefs.setString('crm_session_refresh_token', rt);
      }
      await prefs.setString('crm_session_uid', uid);
      await prefs.setString('crm_session_role', role);
      if (email != null) {
        await prefs.setString('crm_session_email', email);
      }
      if (name != null) {
        await prefs.setString('crm_session_name', name);
      }
      if (mobile != null) {
        await prefs.setString('crm_session_mobile', mobile);
      }
    } catch (_) {}
  }

  static Future<void> clearSession() async {
    token = null;
    refreshToken = null;
    currentUserId = null;
    currentUserRole = null;
    currentUserEmail = null;
    currentUserName = null;
    currentUserMobile = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('crm_session_token');
      await prefs.remove('crm_session_refresh_token');
      await prefs.remove('crm_session_uid');
      await prefs.remove('crm_session_role');
      await prefs.remove('crm_session_email');
      await prefs.remove('crm_session_name');
      await prefs.remove('crm_session_mobile');
    } catch (_) {}
  }

  static Future<bool> tryRefreshToken() async {
    if (_refreshInFlight != null) return _refreshInFlight!;
    final rt = refreshToken;
    if (rt == null || rt.isEmpty) return false;
    final future = () async {
      try {
        final uri = Uri.parse(baseUrl + '/api/v1/auth/refresh');
        final res = await http.post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refreshToken': rt}),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final data = jsonDecode(utf8.decode(res.bodyBytes));
          if (data is Map && data['token'] is String && (data['token'] as String).isNotEmpty) {
            final user = (data['user'] is Map) ? data['user'] as Map : const {};
            await saveSession(
              data['token'].toString(),
              user['id']?.toString() ?? currentUserId ?? '',
              user['role']?.toString() ?? currentUserRole ?? '',
              rt: data['refreshToken']?.toString() ?? rt,
              email: user['email']?.toString() ?? currentUserEmail,
              name: user['name']?.toString() ?? currentUserName,
              mobile: user['mobile']?.toString() ?? currentUserMobile,
            );
            return true;
          }
        }
      } catch (_) {}
      return false;
    }();
    _refreshInFlight = future;
    try {
      return await future;
    } finally {
      _refreshInFlight = null;
    }
  }

  static Map<String, String> headers() {
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer ' + token!,
    };
  }

  static dynamic _decode(http.Response response) {
    dynamic data;
    try {
      final decodedBody = utf8.decode(response.bodyBytes);
      try {
        data = jsonDecode(decodedBody);
      } catch (_) {
        data = decodedBody;
      }
    } catch (_) {
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        data = response.body;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }
    // The API sends the real reason as `detail` on WhatsApp routes; show it,
    // otherwise the screen only ever says "Internal server error".
    var message = (data is Map && data['error'] != null)
        ? data['error'].toString()
        : 'Request failed (' + response.statusCode.toString() + ')';
    if (data is Map && data['detail'] != null) {
      message = message + '\n' + data['detail'].toString();
    }
    throw ApiException(message, response.statusCode);
  }

  static Future<dynamic> _request(String method, String path, {Object? body, bool allowRefresh = true}) async {
    final uri = Uri.parse(baseUrl + path);
    final h = headers();
    http.Response response;
    if (method == 'GET') {
      response = await http.get(uri, headers: h);
    } else if (method == 'DELETE') {
      response = await http.delete(uri, headers: h, body: body == null ? null : jsonEncode(body));
    } else if (method == 'POST') {
      response = await http.post(uri, headers: h, body: body == null ? null : jsonEncode(body));
    } else if (method == 'PUT') {
      response = await http.put(uri, headers: h, body: body == null ? null : jsonEncode(body));
    } else {
      response = await http.patch(uri, headers: h, body: body == null ? null : jsonEncode(body));
    }
    if (response.statusCode == 401 && allowRefresh && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await tryRefreshToken();
      if (refreshed) {
        return _request(method, path, body: body, allowRefresh: false);
      }
      // The refresh token is gone or rejected: keeping the dead session would
      // make every later request 401 silently. Drop it and tell the shell.
      await clearSession();
      onSessionExpired?.call();
    }
    return _decode(response);
  }

  static Future<dynamic> get(String path) => _request('GET', path);
  static Future<dynamic> post(String path, Map<String, dynamic> body) => _request('POST', path, body: body);
  static Future<dynamic> put(String path, Map<String, dynamic> body) => _request('PUT', path, body: body);
  static Future<dynamic> patch(String path, Map<String, dynamic> body) => _request('PATCH', path, body: body);
  static Future<dynamic> delete(String path, {Map<String, dynamic>? body}) => _request('DELETE', path, body: body);
}

List<Map<String, dynamic>> _asList(dynamic data) {
  if (data is List) {
    return data
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
  }
  return [];
}

class ApiService {
  Future<Map<String, dynamic>> login({required String email, required String password}) async {
    final data = await ApiClient.post('/api/v1/auth/login', {'email': email, 'password': password}) as Map<String, dynamic>;
    final t = data['token'] as String? ?? '';
    final rt = data['refreshToken'] as String?;
    final user = (data['user'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    await ApiClient.saveSession(
      t,
      user['id']?.toString() ?? '',
      user['role']?.toString() ?? '',
      rt: rt,
      email: user['email']?.toString() ?? email,
      name: user['name']?.toString(),
      mobile: user['mobile']?.toString(),
    );
    return user;
  }

  Future<void> logout() async {
    try {
      await ApiClient.post('/api/v1/auth/logout', const {});
    } catch (_) {}
    await ApiClient.clearSession();
  }

  Future<Map<String, dynamic>?> me() async {
    final data = await ApiClient.get('/api/v1/auth/me');
    if (data is Map) {
      final user = data.cast<String, dynamic>();
      final email = user['email']?.toString();
      final role = user['role']?.toString();
      final uid = user['id']?.toString();
      final name = user['name']?.toString();
      final mobile = user['mobile']?.toString();
      if (uid != null && uid.isNotEmpty) ApiClient.currentUserId = uid;
      if (role != null && role.isNotEmpty) ApiClient.currentUserRole = role;
      if (email != null && email.isNotEmpty) ApiClient.currentUserEmail = email;
      if (name != null && name.isNotEmpty) ApiClient.currentUserName = name;
      if (mobile != null) ApiClient.currentUserMobile = mobile;
      return user;
    }
    return null;
  }

  Future<void> verifyPassword(String password) async {
    await ApiClient.post('/api/v1/auth/verify-password', {'password': password});
  }

  Future<Map<String, dynamic>> fetchOverviewMetrics() async {
    final data = await ApiClient.get('/api/v1/overview');
    return (data as Map).cast<String, dynamic>();
  }

  Future<List<Map<String, dynamic>>> fetchRegistrations(String roleType) async {
    final data = await ApiClient.get('/api/v1/registrations?role=' + roleType);
    return _asList(data);
  }

  Future<Map<String, dynamic>> fetchRegistrationSummary() async {
    final data = await ApiClient.get('/api/v1/registrations/summary');
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateRegistrationDetails(
    String docId,
    Map<String, dynamic> payload,
  ) async {
    final data = await ApiClient.put('/api/v1/registrations/' + docId, payload);
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<String> createRegisteredUsersExportUrl() async {
    final data = await ApiClient.post('/api/v1/admin/registered-users/export-link', const {});
    if (data is Map && data['url'] != null) {
      final raw = data['url'].toString();
      return raw.startsWith('http') ? raw : ApiClient.baseUrl + raw;
    }
    throw ApiException('Could not generate Excel export link.');
  }

  Future<String> createMonthlyReportExportUrl({
    required String reportType,
    required int year,
    required int month,
  }) async {
    final data = await ApiClient.post('/api/v1/admin/reports/monthly/export-link', {
      'reportType': reportType,
      'year': year,
      'month': month,
    });
    if (data is Map && data['url'] != null) {
      final raw = data['url'].toString();
      return raw.startsWith('http') ? raw : ApiClient.baseUrl + raw;
    }
    throw ApiException('Could not generate monthly report export link.');
  }

  Future<Map<String, dynamic>> fetchAutoNotificationStatus() async {
    final data = await ApiClient.get('/api/v1/admin/auto-notifications/status');
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateAutoNotificationSettings(Map<String, dynamic> payload) async {
    final data = await ApiClient.put('/api/v1/admin/auto-notifications/settings', payload);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> runAutoNotificationsNow() async {
    final data = await ApiClient.post('/api/v1/admin/auto-notifications/run-now', const {});
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> sendBackKyc(String uid, String reason) async {
    final data = await ApiClient.post('/api/v1/users/' + uid + '/kyc/send-back', {'reason': reason});
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> sendBackBank(String uid, String reason) async {
    final data = await ApiClient.post('/api/v1/users/' + uid + '/bank/send-back', {'reason': reason});
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> updateRegistrationStatus({
    required String docId,
    required String uid,
    required String status,
    required String role,
    required Map<String, dynamic> userDetails,
  }) async {
    await ApiClient.patch('/api/v1/registrations/' + docId, {
      'status': status,
      'uid': uid,
      'role': role,
      'userDetails': userDetails,
    });
  }

  Future<List<Map<String, dynamic>>> fetchKycBankUsers() async {
    final data = await ApiClient.get('/api/v1/kyc-bank-users');
    return _asList(data);
  }

  Future<void> updateKycVerification(
    String uid,
    bool completed, {
    String? kycPan,
    String? kycAadhaar,
    String? kycDocUrl,
  }) async {
    await ApiClient.patch('/api/v1/users/' + uid + '/kyc', {
      'completed': completed,
      if (kycPan != null) 'kycPan': kycPan,
      if (kycAadhaar != null) 'kycAadhaar': kycAadhaar,
      if (kycDocUrl != null) 'kycDocUrl': kycDocUrl,
    });
  }

  Future<void> updateBankVerification(
    String uid,
    bool completed, {
    String? bankName,
    String? bankAccountHolder,
    String? bankAccountNumber,
    String? bankIfsc,
    String? bankProofUrl,
  }) async {
    await ApiClient.patch('/api/v1/users/' + uid + '/bank', {
      'completed': completed,
      if (bankName != null) 'bankName': bankName,
      if (bankAccountHolder != null) 'bankAccountHolder': bankAccountHolder,
      if (bankAccountNumber != null) 'bankAccountNumber': bankAccountNumber,
      if (bankIfsc != null) 'bankIfsc': bankIfsc,
      if (bankProofUrl != null) 'bankProofUrl': bankProofUrl,
    });
  }

  Future<void> deleteUserRecord({required String uid, String? collection, String? docId}) async {
    if (uid.trim().isEmpty) {
      // A registration can exist before its user row, so `DELETE /users/` with
      // an empty id never matched a route and the delete silently failed.
      if (docId == null || docId.trim().isEmpty) return;
      await ApiClient.delete('/api/v1/registrations/' + docId);
      return;
    }
    await ApiClient.delete('/api/v1/users/' + uid, body: {
      if (collection != null) 'collection': collection,
      if (docId != null) 'docId': docId,
    });
  }

  Future<List<Map<String, dynamic>>> fetchLoanApplications() async {
    final data = await ApiClient.get('/api/v1/loans');
    return _asList(data);
  }

  Future<void> updateLoanStatus(String docId, String status, {String? rejectionReason}) async {
    await ApiClient.patch('/api/v1/loans/' + docId + '/status', {
      'status': status,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
    });
  }

  Future<Map<String, dynamic>> createLoanApplication({
    required String loanType,
    required String fullName,
    required String mobileNumber,
    required String email,
    required String loanAmount,
    String? salary,
    String? turnover,
    String? fatherName,
    String? motherName,
    String? maritalStatus,
    String? spouseName,
    String? occupation,
    String? personalEmail,
    String? officialEmail,
    String? currentAddress,
    String? officeAddress,
    String? ref1Name,
    String? ref1Mobile,
    String? ref1Address,
    String? ref2Name,
    String? ref2Mobile,
    String? ref2Address,
    Map<String, dynamic>? applicantDocuments,
    List<dynamic>? coApplicants,
    String status = 'Pending',
    String? loginCompanyName,
    String? bankExecutiveName,
    bool isMultiCompanyLogin = false,
    List<Map<String, dynamic>>? additionalCompanyLogins,
    String? gender,
    int? applicantCibil,
    String? panNumber,
    String? aadhaarNumber,
    String? leadId,
    String? referrerId,
    String? referrerName,
    String? salarySlip3mAvailable,
    String? itr3yAvailable,
    String? modeOfSalary,
    String? modeOfIncome,
    Map<String, dynamic>? financialVerifications,
    String? rejectionReason,
  }) async {
    final res = await ApiClient.post('/api/v1/loans', {
      if (leadId != null) 'lead_id': leadId,
      if (referrerId != null) 'referrer_id': referrerId,
      if (referrerName != null) 'referrer_name': referrerName,
      'loan_type': loanType,
      'full_name': fullName,
      'pan_number': panNumber,
      'aadhaar_number': aadhaarNumber,
      'mobile_number': mobileNumber,
      'email': email,
      'loan_amount': loanAmount,
      'salary': salary,
      'turnover': turnover,
      'father_name': fatherName,
      'mother_name': motherName,
      'marital_status': maritalStatus,
      'spouse_name': spouseName,
      'occupation': occupation,
      'personal_email': personalEmail,
      'official_email': officialEmail,
      'current_address': currentAddress,
      'office_address': officeAddress,
      'ref1_name': ref1Name,
      'ref1_mobile': ref1Mobile,
      'ref1_address': ref1Address,
      'ref2_name': ref2Name,
      'ref2_mobile': ref2Mobile,
      'ref2_address': ref2Address,
      'applicant_documents': applicantDocuments,
      'co_applicants': coApplicants,
      'status': status,
      'login_company_name': loginCompanyName,
      'bank_executive_name': bankExecutiveName,
      'is_multi_company_login': isMultiCompanyLogin,
      'additional_company_logins': additionalCompanyLogins ?? const [],
      'gender': gender,
      'applicant_cibil': applicantCibil,
      'salary_slip_3m_available': salarySlip3mAvailable,
      'itr_3y_available': itr3yAvailable,
      'mode_of_salary': modeOfSalary,
      'mode_of_income': modeOfIncome,
      if (financialVerifications != null) 'financial_verifications': financialVerifications,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> updateLoanApplication({
    required String docId,
    required String loanType,
    required String fullName,
    required String mobileNumber,
    required String email,
    required String loanAmount,
    String? salary,
    String? turnover,
    String? fatherName,
    String? motherName,
    String? maritalStatus,
    String? spouseName,
    String? occupation,
    String? personalEmail,
    String? officialEmail,
    String? currentAddress,
    String? officeAddress,
    String? ref1Name,
    String? ref1Mobile,
    String? ref1Address,
    String? ref2Name,
    String? ref2Mobile,
    String? ref2Address,
    Map<String, dynamic>? applicantDocuments,
    List<dynamic>? coApplicants,
    required String status,
    String? loginCompanyName,
    String? bankExecutiveName,
    bool isMultiCompanyLogin = false,
    List<Map<String, dynamic>>? additionalCompanyLogins,
    String? gender,
    int? applicantCibil,
    String? panNumber,
    String? aadhaarNumber,
    String? leadId,
    String? referrerId,
    String? referrerName,
    bool updateReferrer = false,
    String? salarySlip3mAvailable,
    String? itr3yAvailable,
    String? modeOfSalary,
    String? modeOfIncome,
    Map<String, dynamic>? financialVerifications,
    String? rejectionReason,
  }) async {
    await ApiClient.put('/api/v1/loans/' + docId, {
      if (leadId != null) 'lead_id': leadId,
      if (updateReferrer || referrerId != null) 'referrer_id': referrerId,
      if (updateReferrer || referrerName != null) 'referrer_name': referrerName,
      'loan_type': loanType,
      'full_name': fullName,
      'pan_number': panNumber,
      'aadhaar_number': aadhaarNumber,
      'mobile_number': mobileNumber,
      'email': email,
      'loan_amount': loanAmount,
      'salary': salary,
      'turnover': turnover,
      'father_name': fatherName,
      'mother_name': motherName,
      'marital_status': maritalStatus,
      'spouse_name': spouseName,
      'occupation': occupation,
      'personal_email': personalEmail,
      'official_email': officialEmail,
      'current_address': currentAddress,
      'office_address': officeAddress,
      'ref1_name': ref1Name,
      'ref1_mobile': ref1Mobile,
      'ref1_address': ref1Address,
      'ref2_name': ref2Name,
      'ref2_mobile': ref2Mobile,
      'ref2_address': ref2Address,
      'applicant_documents': applicantDocuments,
      'co_applicants': coApplicants,
      'status': status,
      'login_company_name': loginCompanyName,
      'bank_executive_name': bankExecutiveName,
      'is_multi_company_login': isMultiCompanyLogin,
      'additional_company_logins': additionalCompanyLogins ?? const [],
      'gender': gender,
      'applicant_cibil': applicantCibil,
      'salary_slip_3m_available': salarySlip3mAvailable,
      'itr_3y_available': itr3yAvailable,
      'mode_of_salary': modeOfSalary,
      'mode_of_income': modeOfIncome,
      if (financialVerifications != null) 'financial_verifications': financialVerifications,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
    });
  }

  Future<Map<String, dynamic>> triggerLoanFinancialFetch(
    String loanId,
    Map<String, dynamic> payload,
  ) async {
    final data = await ApiClient.post('/api/v1/loans/$loanId/financial-fetch', payload);
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> saveLoanFinancialVerifications(
    String loanId, {
    required Map<String, dynamic> financialVerifications,
    int? applicantCibil,
    List<dynamic>? coApplicants,
  }) async {
    final data = await ApiClient.put('/api/v1/loans/$loanId/financial-verifications', {
      'financial_verifications': financialVerifications,
      if (applicantCibil != null) 'applicant_cibil': applicantCibil,
      if (coApplicants != null) 'co_applicants': coApplicants,
    });
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<List<Map<String, dynamic>>> fetchReferrals() async {
    final data = await ApiClient.get('/api/v1/referrals');
    return _asList(data);
  }

  Future<void> updateReferralStatus(String docId, String status, {String? rejectionReason}) async {
    await ApiClient.patch('/api/v1/referrals/' + docId + '/status', {
      'status': status,
      if (rejectionReason != null) 'rejection_reason': rejectionReason,
    });
  }

  Future<List<Map<String, dynamic>>> fetchInsuranceApplications() async {
    final data = await ApiClient.get('/api/v1/insurance-applications');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createInsuranceApplication(Map<String, dynamic> payload) async {
    final data = await ApiClient.post('/api/v1/insurance-applications', payload);
    if (data is Map) return data.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> updateInsuranceStatus(String id, String status) async {
    await ApiClient.patch('/api/v1/insurance-applications/' + id + '/status', {'status': status});
  }

  Future<void> createReferral({
    required String referrerId,
    required String friendName,
    required String friendMobile,
    required String friendEmail,
    required String relationship,
    required String loanType,
    required String estimatedAmount,
    required bool consentGiven,
    String? documentUrl,
    String? leadId,
    String status = 'Invited',
  }) async {
    await ApiClient.post('/api/v1/referrals', {
      'referrer_id': referrerId,
      'friend_name': friendName,
      'friend_mobile': friendMobile,
      'friend_email': friendEmail,
      'relationship': relationship,
      'loan_type': loanType,
      'estimated_amount': estimatedAmount,
      'document_url': documentUrl,
      'lead_id': leadId,
      'consent_given': consentGiven,
      'status': status,
    });
  }

  Future<List<Map<String, dynamic>>> fetchAdminPosts() async {
    final data = await ApiClient.get('/api/v1/admin-posts');
    return _asList(data);
  }

  Future<void> createAdminPost(String title, String content, String imageUrl) async {
    await ApiClient.post('/api/v1/admin-posts', {
      'title': title,
      'content': content,
      'imageUrl': imageUrl,
    });
  }

  Future<void> deleteAdminPost(String id) async {
    await ApiClient.delete('/api/v1/admin-posts/' + id);
  }

  // ---------- Blog ----------
  Future<List<Map<String, dynamic>>> fetchBlogPosts({String? status}) async {
    final data = await ApiClient.get(
      status != null && status.isNotEmpty ? '/api/v1/admin/blog?status=$status' : '/api/v1/admin/blog');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createBlogPost(Map<String, dynamic> post) async {
    return Map<String, dynamic>.from(await ApiClient.post('/api/v1/admin/blog', post));
  }

  Future<Map<String, dynamic>> updateBlogPost(String id, Map<String, dynamic> post) async {
    return Map<String, dynamic>.from(await ApiClient.put('/api/v1/admin/blog/$id', post));
  }

  Future<void> deleteBlogPost(String id) async {
    await ApiClient.delete('/api/v1/admin/blog/$id');
  }

  Future<List<Map<String, dynamic>>> fetchBlogCategories() async {
    final data = await ApiClient.get('/api/v1/admin/blog-categories');
    return _asList(data);
  }

  Future<void> createBlogCategory(String name, String slug, String language) async {
    await ApiClient.post('/api/v1/admin/blog-categories', {
      'name': name,
      'slug': slug,
      'language': language,
    });
  }

  Future<void> deleteBlogCategory(String id) async {
    await ApiClient.delete('/api/v1/admin/blog-categories/$id');
  }

  Future<List<Map<String, dynamic>>> fetchNewsFeed() async {
    final data = await ApiClient.get('/api/v1/news-feed');
    return _asList(data);
  }

  Future<void> deleteNewsFeedPost(String id) async {
    await ApiClient.delete('/api/v1/news-feed/' + id);
  }

  Future<List<Map<String, dynamic>>> fetchCrmBankerSharedFiles() async {
    final data = await ApiClient.get('/api/v1/crm/banker-shared-files');
    return _asList(data);
  }

  Future<List<Map<String, dynamic>>> fetchBankersMatchingPolicy({String? loanType, num? loanAmount, int? cibil}) async {
    final q = <String, String>{};
    if (loanType != null && loanType.isNotEmpty) q['loan_type'] = loanType;
    if (loanAmount != null) q['loan_amount'] = loanAmount.toString();
    if (cibil != null) q['cibil_score'] = cibil.toString();
    final uri = Uri(path: '/api/v1/crm/bankers-matching-policy', queryParameters: q.isNotEmpty ? q : null);
    final data = await ApiClient.get(uri.toString());
    return _asList(data);
  }

  Future<void> shareFileWithBanker(Map<String, dynamic> payload) async {
    await ApiClient.post('/api/v1/crm/share-file-banker', payload);
  }

  Future<List<Map<String, dynamic>>> fetchStatuses() async {
    final data = await ApiClient.get('/api/v1/statuses');
    return _asList(data);
  }

  Future<void> deleteStatus(String id) async {
    await ApiClient.delete('/api/v1/statuses/' + id);
  }

  Future<List<Map<String, dynamic>>> fetchBankPolicies() async {
    final data = await ApiClient.get('/api/v1/bank-policies');
    return _asList(data);
  }

  Future<void> saveBankPolicy({
    String? docId,
    required String bankName,
    required String bankerName,
    required String bankerMobile,
    String? officeAddress,
    String? l1ManagerName,
    String? l1ManagerMobile,
    String? l2ManagerName,
    String? l2ManagerMobile,
    required String loanType,
    required String productType,
    required String vertical,
    String? segment,
    required int minCibil,
    required String minIncome,
    required String minTicketSize,
    required String maxTicketSize,
    String? ltvRatio,
    String? ltvOnPlot,
    required String mProfileAllowed,
    required int maxAllowedBounces,
    required String geoRadius,
    required String loginFee,
    required String interestRate,
    required String processingFee,
    required String specialFeatures,
    required String tatDays,
    String? ageLimit,
    String? foirNorms,
    String? existingObligations,
    String? employmentStability,
    String? repaymentTenure,
    String? roadWindingPropertyFunding,
    String? gramPanchayatPropertyFunding,
    String? notaryToRegistryFunding,
    String? gramPanchayatPattaFunding,
    String? dronPattaFunding,
    String? highestTicketSizeNotary,
    String? highTensionLineFunding,
    String? withoutDiversionPropertyFunding,
    String? onlyDiversionPropertyFunding,
    String? akvnPropertyFunding,
    String? greenBeltPropertyFunding,
    String? plotPurchase,
    String? plotMortgage,
    String? incomeAssessmentPrograms,
    String? isSalarySlipRequired,
    String? residenceOwnershipType,
    String? businessOwnershipType,
    String? isGstRequired,
    String? isItrRequired,
    String? isUdyamRequired,
    String? isCurrentAccountRequired,
    String? bankingsConsidered,
    String? approvedPincodes,
    String? onePagerPolicyUrl,
    String? status,
  }) async {
    final body = {
      'bank_name': bankName,
      'banker_name': bankerName,
      'banker_mobile': bankerMobile,
      'office_address': officeAddress,
      'l1_manager_name': l1ManagerName,
      'l1_manager_mobile': l1ManagerMobile,
      'l2_manager_name': l2ManagerName,
      'l2_manager_mobile': l2ManagerMobile,
      'loan_type': loanType,
      'product_type': productType,
      'vertical': vertical,
      'segment': segment,
      'min_cibil': minCibil,
      'min_income': minIncome,
      'min_ticket_size': minTicketSize,
      'max_ticket_size': maxTicketSize,
      'ticket_size': minTicketSize + ' - ' + maxTicketSize,
      'max_loan_amount': maxTicketSize,
      'ltv_ratio': ltvRatio,
      'ltv_on_plot': ltvOnPlot,
      'm_profile_allowed': mProfileAllowed,
      'max_allowed_bounces': maxAllowedBounces,
      'geo_radius': geoRadius,
      'login_fee': loginFee,
      'interest_rate': interestRate,
      'processing_fee': processingFee,
      'special_features': specialFeatures,
      'tat_days': tatDays,
      'age_limit': ageLimit,
      'foir_norms': foirNorms,
      'existing_obligations': existingObligations,
      'employment_stability': employmentStability,
      'repayment_tenure': repaymentTenure,
      'road_winding_property_funding': roadWindingPropertyFunding,
      'gram_panchayat_property_funding': gramPanchayatPropertyFunding,
      'notary_to_registry_funding': notaryToRegistryFunding,
      'gram_panchayat_patta_funding': gramPanchayatPattaFunding,
      'dron_patta_funding': dronPattaFunding,
      'highest_ticket_size_notary': highestTicketSizeNotary,
      'high_tension_line_funding': highTensionLineFunding,
      'without_diversion_property_funding': withoutDiversionPropertyFunding,
      'only_diversion_property_funding': onlyDiversionPropertyFunding,
      'akvn_property_funding': akvnPropertyFunding,
      'green_belt_property_funding': greenBeltPropertyFunding,
      'plot_purchase': plotPurchase,
      'plot_mortgage': plotMortgage,
      'income_assessment_programs': incomeAssessmentPrograms,
      'is_salary_slip_required': isSalarySlipRequired,
      'residence_ownership_type': residenceOwnershipType,
      'business_ownership_type': businessOwnershipType,
      'is_gst_required': isGstRequired,
      'is_itr_required': isItrRequired,
      'is_udyam_required': isUdyamRequired,
      'is_current_account_required': isCurrentAccountRequired,
      'bankings_considered': bankingsConsidered,
      'approved_pincodes': approvedPincodes,
      'one_pager_policy_url': onePagerPolicyUrl,
      'status': status ?? 'approved',
    };
    if (docId != null && docId.isNotEmpty) {
      await ApiClient.put('/api/v1/bank-policies/' + docId, body);
    } else {
      await ApiClient.post('/api/v1/bank-policies', body);
    }
  }

  Future<List<Map<String, dynamic>>> fetchBroadcastHistory() async {
    final data = await ApiClient.get('/api/v1/broadcasts');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createBroadcast({
    required List<String> audiences,
    required bool sendWhatsapp,
    required bool sendEmail,
    required String subject,
    required String message,
    bool sendPush = false,
  }) async {
    final data = await ApiClient.post('/api/v1/broadcasts', {
      'audiences': audiences,
      'send_whatsapp': sendWhatsapp,
      'send_email': sendEmail,
      'send_push': sendPush,
      'subject': subject,
      'message': message,
    });
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> fetchBanners() async {
    final data = await ApiClient.get('/api/v1/admin/banners');
    return _asList(data);
  }

  Future<void> createBanner({
    required String title,
    required String subtitle,
    required String colorHex,
    String? imageUrl,
    bool isActive = true,
  }) async {
    await ApiClient.post('/api/v1/banners', {
      'title': title,
      'subtitle': subtitle,
      'color_hex': colorHex,
      'image_url': imageUrl,
      'is_active': isActive,
    });
  }

  Future<void> updateBannerStatus(String id, bool isActive) async {
    await ApiClient.patch('/api/v1/banners/' + id + '/status', {
      'is_active': isActive,
    });
  }

  Future<void> deleteBanner(String id) async {
    await ApiClient.delete('/api/v1/banners/' + id);
  }

  Future<List<Map<String, dynamic>>> fetchAppUploadedPolicies() async {
    final data = await ApiClient.get('/api/v1/admin/app-uploaded-policies');
    return _asList(data);
  }

  Future<void> approveBankPolicy(String id, [Map<String, dynamic>? updates]) async {
    await ApiClient.patch('/api/v1/admin/bank-policies/' + id + '/approve', updates ?? {});
  }

  Future<void> rejectBankPolicy(String id, String reason) async {
    await ApiClient.patch('/api/v1/admin/bank-policies/' + id + '/reject', {'reason': reason});
  }

  Future<Map<String, dynamic>> convertReferralToLoan(String referralId, Map<String, dynamic> loanData) async {
    final res = await ApiClient.post('/api/v1/referrals/' + referralId + '/convert-to-loan', loanData);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  // ==================== DAILY LEADS ====================

  Future<List<Map<String, dynamic>>> fetchDailyLeads() async {
    final data = await ApiClient.get('/api/v1/daily-leads');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createDailyLead(Map<String, dynamic> payload) async {
    final res = await ApiClient.post('/api/v1/daily-leads', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> updateDailyLead(String id, Map<String, dynamic> payload) async {
    final res = await ApiClient.put('/api/v1/daily-leads/' + id, payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> updateDailyLeadStatus(String id, String status, {String? nextFollowupAt}) async {
    final res = await ApiClient.patch('/api/v1/daily-leads/' + id + '/status', {
      'status': status,
      if (nextFollowupAt != null) 'next_followup_at': nextFollowupAt,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> deleteDailyLead(String id) async {
    await ApiClient.delete('/api/v1/daily-leads/' + id);
  }

  Future<void> deleteLoanApplication(String id) async {
    await ApiClient.delete('/api/v1/loans/' + id);
  }

  Future<void> deleteReferral(String id) async {
    await ApiClient.delete('/api/v1/referrals/' + id);
  }

  Future<void> deleteBankPolicy(String id) async {
    await ApiClient.delete('/api/v1/bank-policies/' + id);
  }

  Future<Map<String, dynamic>> convertDailyLeadToLoan(String id, [Map<String, dynamic>? overrides]) async {
    final res = await ApiClient.post('/api/v1/daily-leads/' + id + '/convert-to-loan', overrides ?? const {});
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> parseDailyLeadsSpreadsheet(
    List<int> bytes, {
    String? altMobileCol,
  }) async {
    final query = (altMobileCol != null && altMobileCol.trim().isNotEmpty)
        ? '?alt_mobile_col=${Uri.encodeQueryComponent(altMobileCol.trim())}'
        : '';
    final uri = Uri.parse(ApiClient.baseUrl + '/api/v1/daily-leads/import/parse' + query);
    final response = await http.post(
      uri,
      headers: {
        'Content-Type': 'application/octet-stream',
        if (ApiClient.token != null) 'Authorization': 'Bearer ' + ApiClient.token!,
      },
      body: bytes,
    );
    final decoded = ApiClient._decode(response);
    if (decoded is Map) return decoded.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> bulkImportDailyLeads({
    required List<Map<String, dynamic>> leads,
    Map<String, dynamic>? defaults,
    bool skipDuplicates = true,
    List<String>? distributeTo,
  }) async {
    final res = await ApiClient.post('/api/v1/daily-leads/bulk', {
      'leads': leads,
      if (defaults != null) 'defaults': defaults,
      'skip_duplicates': skipDuplicates,
      if (distributeTo != null && distributeTo.isNotEmpty) 'distribute_to': distributeTo,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> assignDailyLeads({
    required String mode,
    List<String>? leadIds,
    String? employeeId,
    List<String>? employeeIds,
    Map<String, int>? customCounts,
    List<Map<String, dynamic>>? assignments,
  }) async {
    final payload = <String, dynamic>{
      'mode': mode,
      if (leadIds != null) 'lead_ids': leadIds,
      if (mode == 'single') 'employee_id': employeeId,
      if (employeeIds != null) 'employee_ids': employeeIds,
      if (customCounts != null) 'custom_counts': customCounts,
      if (assignments != null) 'assignments': assignments,
    };
    final res = await ApiClient.post('/api/v1/daily-leads/assign', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchDailyLeadGreetingSettings() async {
    final data = await ApiClient.get('/api/v1/daily-leads/greeting-settings');
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> updateDailyLeadGreetingLink(String greetingLink) async {
    final res = await ApiClient.put('/api/v1/daily-leads/greeting-settings', {
      'greeting_link': greetingLink,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true, 'greeting_link': greetingLink};
  }

  // ==================== CRM EMPLOYEES & TARGETS ====================

  Future<List<Map<String, dynamic>>> fetchCrmEmployees({bool includeAdmin = false}) async {
    final path = includeAdmin ? '/api/v1/crm-employees?include_admin=1' : '/api/v1/crm-employees';
    final data = await ApiClient.get(path);
    return _asList(data);
  }

  Future<Map<String, dynamic>> updateCrmEmployee(
    String id, {
    String? name,
    String? designation,
    String? mobile,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (designation != null) body['designation'] = designation;
    if (mobile != null) body['mobile'] = mobile;
    final res = await ApiClient.patch('/api/v1/crm-employees/' + id, body);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchEmployeeTargets({
    String? employeeId,
    String? periodType,
    String? status,
  }) async {
    final params = <String>[];
    if (employeeId != null && employeeId.isNotEmpty && employeeId != 'all') {
      params.add('employee_id=' + Uri.encodeQueryComponent(employeeId));
    }
    if (periodType != null && periodType.isNotEmpty && periodType != 'all') {
      params.add('period_type=' + Uri.encodeQueryComponent(periodType));
    }
    if (status != null && status.isNotEmpty && status != 'all') {
      params.add('status=' + Uri.encodeQueryComponent(status));
    }
    final query = params.isEmpty ? '' : '?' + params.join('&');
    final data = await ApiClient.get('/api/v1/employee-targets' + query);
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> createEmployeeTarget(Map<String, dynamic> payload) async {
    final res = await ApiClient.post('/api/v1/employee-targets', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> createBulkEmployeeTargets(List<Map<String, dynamic>> targets) async {
    final res = await ApiClient.post('/api/v1/employee-targets', {'targets': targets});
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> updateEmployeeTarget(String id, Map<String, dynamic> payload) async {
    final res = await ApiClient.put('/api/v1/employee-targets/' + id, payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> deleteEmployeeTarget(String id) async {
    await ApiClient.delete('/api/v1/employee-targets/' + id);
  }

  // ==================== BANK / NBFC CODE LIST ====================

  Future<List<Map<String, dynamic>>> fetchAdminBankCodes() async {
    final data = await ApiClient.get('/api/v1/admin/bank-codes');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createBankCode(Map<String, dynamic> payload) async {
    final res = await ApiClient.post('/api/v1/admin/bank-codes', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> updateBankCode(String id, Map<String, dynamic> payload) async {
    await ApiClient.put('/api/v1/admin/bank-codes/' + id, payload);
  }

  Future<void> deleteBankCode(String id) async {
    await ApiClient.delete('/api/v1/admin/bank-codes/' + id);
  }

  // ==================== HOME PROMO VIDEO (MY LOAN) ====================

  Future<List<Map<String, dynamic>>> fetchAdminPromoVideos() async {
    final data = await ApiClient.get('/api/v1/admin/promo-videos');
    return _asList(data);
  }

  Future<Map<String, dynamic>> createPromoVideo({
    required String title,
    String? subtitle,
    required String videoUrl,
    bool isActive = true,
  }) async {
    final res = await ApiClient.post('/api/v1/admin/promo-videos', {
      'title': title,
      'subtitle': subtitle ?? '',
      'video_url': videoUrl,
      'is_active': isActive,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> updatePromoVideo(String id, {String? title, String? subtitle, bool? isActive}) async {
    final body = <String, dynamic>{};
    if (title != null) body['title'] = title;
    if (subtitle != null) body['subtitle'] = subtitle;
    if (isActive != null) body['is_active'] = isActive;
    await ApiClient.patch('/api/v1/admin/promo-videos/' + id, body);
  }

  Future<void> deletePromoVideo(String id) async {
    await ApiClient.delete('/api/v1/admin/promo-videos/' + id);
  }

  // ==================== AI BANNER & VIDEO STUDIO ====================

  Future<Map<String, dynamic>> generateAiBannerAndVideo({
    required String prompt,
    String lang = 'en',
    String style = 'corporate_gold',
    bool generateBanner = true,
    bool generateVideo = true,
  }) async {
    final res = await ApiClient.post('/api/v1/admin/ai/generate-creative', {
      'prompt': prompt,
      'lang': lang,
      'style': style,
      'generate_banner': generateBanner,
      'generate_video': generateVideo,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  // ==================== WFH JOB & PARTNER ASSOCIATES ====================

  Future<Map<String, dynamic>> fetchWfhAssociates() async {
    final data = await ApiClient.get('/api/v1/admin/wfh-associates');
    if (data is Map) return data.cast<String, dynamic>();
    return <String, dynamic>{};
  }

  Future<List<String>> parsePincodesFromFile(List<int> bytes) async {
    final pins = <String>{};
    try {
      final uri = Uri.parse(ApiClient.baseUrl + '/api/v1/parse-pincodes');
      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/octet-stream',
          if (ApiClient.token != null) 'Authorization': 'Bearer ' + ApiClient.token!,
        },
        body: bytes,
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map && decoded['pincodes'] is List) {
          for (final p in decoded['pincodes']) {
            if (p != null && p.toString().trim().isNotEmpty) {
              pins.add(p.toString().trim());
            }
          }
        }
      }
    } catch (_) {}

    try {
      final rawText = String.fromCharCodes(bytes).replaceAll(RegExp(r'<[^>]+>'), ' ');
      final regex = RegExp(r'\b[1-9]\d{5}\b');
      for (final m in regex.allMatches(rawText)) {
        final val = m.group(0);
        if (val != null) pins.add(val);
      }
    } catch (_) {}

    return pins.toList();
  }

  // ==================== ADMIN-ONLY B2B / CUSTOMER CREATE ====================

  Future<Map<String, dynamic>> createAdminRegistration(Map<String, dynamic> payload) async {
    final res = await ApiClient.post('/api/v1/admin/registrations', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  // ==================== ATTENDANCE & LEAVES (EMPLOYEES + ADMIN) ====================

  Future<Map<String, dynamic>> fetchAttendance({int? year, int? month, String? employeeId}) async {
    final params = <String>[];
    if (year != null) params.add('year=$year');
    if (month != null) params.add('month=$month');
    if (employeeId != null && employeeId.isNotEmpty) {
      params.add('employee_id=${Uri.encodeQueryComponent(employeeId)}');
    }
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient.get('/api/v1/attendance$q');
    if (res is Map) return res.cast<String, dynamic>();
    return {};
  }

  Future<Map<String, dynamic>> markAttendance({
    String status = 'present',
    String? action,
    String? notes,
    String? employeeId,
    String? attendanceDate,
  }) async {
    final body = <String, dynamic>{'status': status};
    if (action != null && action.isNotEmpty) body['action'] = action;
    if (notes != null) body['notes'] = notes;
    if (employeeId != null && employeeId.isNotEmpty) body['employee_id'] = employeeId;
    if (attendanceDate != null && attendanceDate.isNotEmpty) body['attendance_date'] = attendanceDate;
    final res = await ApiClient.post('/api/v1/attendance/mark', body);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchLeaves({String? status, String? employeeId, String? monthPrefix}) async {
    final params = <String>[];
    if (status != null && status.isNotEmpty && status != 'all') {
      params.add('status=${Uri.encodeQueryComponent(status)}');
    }
    if (employeeId != null && employeeId.isNotEmpty && employeeId != 'all') {
      params.add('employee_id=${Uri.encodeQueryComponent(employeeId)}');
    }
    if (monthPrefix != null && monthPrefix.isNotEmpty) {
      params.add('month_prefix=${Uri.encodeQueryComponent(monthPrefix)}');
    }
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient.get('/api/v1/leaves$q');
    if (res is Map) return res.cast<String, dynamic>();
    return {};
  }

  Future<Map<String, dynamic>> applyLeave({
    required String leaveType,
    required String startDate,
    required String endDate,
    required String reason,
  }) async {
    final res = await ApiClient.post('/api/v1/leaves', {
      'leave_type': leaveType,
      'start_date': startDate,
      'end_date': endDate,
      'reason': reason,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> updateLeaveStatus(
    String id, {
    required String status,
    String? reviewRemarks,
  }) async {
    final res = await ApiClient.patch('/api/v1/leaves/$id/status', {
      'status': status,
      if (reviewRemarks != null) 'review_remarks': reviewRemarks,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchAttendanceRegularizations({
    String? status,
    String? employeeId,
    String? monthPrefix,
  }) async {
    final params = <String>[];
    if (status != null && status.isNotEmpty && status != 'all') {
      params.add('status=${Uri.encodeQueryComponent(status)}');
    }
    if (employeeId != null && employeeId.isNotEmpty && employeeId != 'all') {
      params.add('employee_id=${Uri.encodeQueryComponent(employeeId)}');
    }
    if (monthPrefix != null && monthPrefix.isNotEmpty) {
      params.add('month_prefix=${Uri.encodeQueryComponent(monthPrefix)}');
    }
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient.get('/api/v1/attendance/regularizations$q');
    if (res is Map) return res.cast<String, dynamic>();
    return {};
  }

  Future<Map<String, dynamic>> requestAttendanceRegularization({
    required String attendanceDate,
    String requestedStatus = 'present',
    String? requestedCheckIn,
    String? requestedCheckOut,
    required String reason,
  }) async {
    final body = <String, dynamic>{
      'attendance_date': attendanceDate,
      'requested_status': requestedStatus,
      'reason': reason,
    };
    if (requestedCheckIn != null && requestedCheckIn.isNotEmpty) {
      body['requested_check_in'] = requestedCheckIn;
    }
    if (requestedCheckOut != null && requestedCheckOut.isNotEmpty) {
      body['requested_check_out'] = requestedCheckOut;
    }
    final res = await ApiClient.post('/api/v1/attendance/regularizations', body);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> updateAttendanceRegularizationStatus(
    String id, {
    required String status,
    String? reviewRemarks,
  }) async {
    final res = await ApiClient.patch('/api/v1/attendance/regularizations/$id/status', {
      'status': status,
      if (reviewRemarks != null && reviewRemarks.trim().isNotEmpty)
        'review_remarks': reviewRemarks.trim(),
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  // ==================== SALARY SETUP, INCENTIVE STRUCTURES & AUTOMATIC SALARY SLIPS ====================

  Future<Map<String, dynamic>> fetchIncentiveStructures() async {
    final res = await ApiClient.get('/api/v1/salary/incentive-structures');
    if (res is Map) return res.cast<String, dynamic>();
    return {};
  }

  Future<Map<String, dynamic>> updateIncentiveStructure(
    String category,
    Map<String, dynamic> payload,
  ) async {
    final res = await ApiClient.put('/api/v1/salary/incentive-structures/$category', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<List<Map<String, dynamic>>> fetchSalaryProfiles() async {
    final res = await ApiClient.get('/api/v1/salary/profiles');
    if (res is Map && res['profiles'] is List) {
      return _asList(res['profiles']);
    }
    return [];
  }

  Future<Map<String, dynamic>> saveSalaryProfile(String employeeId, Map<String, dynamic> payload) async {
    final res = await ApiClient.put('/api/v1/salary/profiles/$employeeId', payload);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> generateSalarySlips({
    required int year,
    required int month,
    String? employeeId,
    String? notes,
    Map<String, Map<String, dynamic>>? disbursements,
    double? unsecuredDisbursement,
    double? securedDisbursement,
    double? extraUnsecuredDisbursement,
    double? extraSecuredDisbursement,
    String? incentiveCategory,
  }) async {
    final res = await ApiClient.post('/api/v1/salary/slips/generate', {
      'year': year,
      'month': month,
      if (employeeId != null && employeeId.isNotEmpty) 'employee_id': employeeId,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      if (disbursements != null && disbursements.isNotEmpty) 'disbursements': disbursements,
      if (unsecuredDisbursement != null) 'unsecured_disbursement': unsecuredDisbursement,
      if (securedDisbursement != null) 'secured_disbursement': securedDisbursement,
      if (extraUnsecuredDisbursement != null) 'extra_unsecured_disbursement': extraUnsecuredDisbursement,
      if (extraSecuredDisbursement != null) 'extra_secured_disbursement': extraSecuredDisbursement,
      if (incentiveCategory != null && incentiveCategory.isNotEmpty) 'incentive_category': incentiveCategory,
    });
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<Map<String, dynamic>> fetchSalarySlips({int? year, int? month, String? employeeId}) async {
    final params = <String>[];
    if (year != null) params.add('year=$year');
    if (month != null) params.add('month=$month');
    if (employeeId != null && employeeId.isNotEmpty && employeeId != 'all') {
      params.add('employee_id=${Uri.encodeQueryComponent(employeeId)}');
    }
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient.get('/api/v1/salary/slips$q');
    if (res is Map) return res.cast<String, dynamic>();
    return {};
  }

  Future<String> createSalarySlipPrintUrl(String slipId) async {
    final res = await ApiClient.post('/api/v1/salary/slips/$slipId/print-link', {});
    if (res is Map && res['url'] != null) {
      final path = res['url'].toString();
      if (path.startsWith('http://') || path.startsWith('https://')) return path;
      return '${ApiClient.baseUrl}$path';
    }
    throw ApiException('Could not generate printable salary slip link.');
  }

  // ==================== WEBSITE CAREER APPLICATIONS (ADMIN ONLY) ====================

  Future<List<Map<String, dynamic>>> fetchCareerApplications({String? status}) async {
    final q = (status != null && status.isNotEmpty && status != 'All')
        ? '?status=${Uri.encodeQueryComponent(status)}'
        : '';
    final res = await ApiClient.get('/api/v1/career-applications$q');
    if (res is Map && res['applications'] is List) {
      return _asList(res['applications']);
    }
    return [];
  }

  Future<void> updateCareerApplicationStatus(String id, String status, {String? remarks}) async {
    await ApiClient.patch('/api/v1/career-applications/$id/status', {
      'status': status,
      if (remarks != null) 'remarks': remarks,
    });
  }

  Future<void> deleteCareerApplication(String id) async {
    await ApiClient.delete('/api/v1/career-applications/$id');
  }

  // ==================== CIBIL PDF ANALYZER & COMPLETE EXCEL EXPORT ====================

  Future<Map<String, dynamic>> analyzeCibilPdf({
    required Uint8List pdfBytes,
    required String fileName,
    String? extractedText,
    String? loanApplicationId,
  }) async {
    Future<http.StreamedResponse> sendOnce() async {
      final uri = Uri.parse('${ApiClient.baseUrl}/api/v1/admin/cibil/analyze');
      final req = http.MultipartRequest('POST', uri);
      if (ApiClient.token != null && ApiClient.token!.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer ${ApiClient.token}';
      }
      if (extractedText != null && extractedText.trim().isNotEmpty) {
        req.fields['extracted_text'] = extractedText;
      }
      if (loanApplicationId != null && loanApplicationId.trim().isNotEmpty) {
        req.fields['loan_application_id'] = loanApplicationId.trim();
      }
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          pdfBytes,
          filename: fileName.endsWith('.pdf') ? fileName : '$fileName.pdf',
          contentType: MediaType('application', 'pdf'),
        ),
      );
      return req.send();
    }

    var streamed = await sendOnce();
    if (streamed.statusCode == 401 && await ApiClient.tryRefreshToken()) {
      streamed = await sendOnce();
    }
    final res = await http.Response.fromStream(streamed);
    final bodyText = utf8.decode(res.bodyBytes);
    dynamic decoded;
    try {
      decoded = jsonDecode(bodyText);
    } catch (_) {
      decoded = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (decoded is Map) return decoded.cast<String, dynamic>();
      return {'success': true};
    }
    final errMsg = (decoded is Map)
        ? (decoded['message'] ?? decoded['error'] ?? 'CIBIL analysis failed (${res.statusCode})').toString()
        : 'CIBIL analysis failed (${res.statusCode})';
    throw ApiException(errMsg, res.statusCode);
  }

  Future<List<Map<String, dynamic>>> fetchCibilAnalyses({
    String? loanApplicationId,
    String? query,
  }) async {
    final params = <String>[];
    if (loanApplicationId != null && loanApplicationId.trim().isNotEmpty) {
      params.add('loan_application_id=${Uri.encodeQueryComponent(loanApplicationId.trim())}');
    }
    if (query != null && query.trim().isNotEmpty) {
      params.add('q=${Uri.encodeQueryComponent(query.trim())}');
    }
    final q = params.isEmpty ? '' : '?${params.join('&')}';
    final res = await ApiClient.get('/api/v1/admin/cibil/analyses$q');
    if (res is Map && res['analyses'] is List) {
      return _asList(res['analyses']);
    }
    return [];
  }

  Future<Map<String, dynamic>> fetchCibilAnalysisDetail(String id) async {
    final res = await ApiClient.get('/api/v1/admin/cibil/analyses/${Uri.encodeComponent(id)}');
    if (res is Map && res['analysis'] is Map) {
      return (res['analysis'] as Map).cast<String, dynamic>();
    }
    throw ApiException('CIBIL analysis record not found.');
  }

  Future<Map<String, dynamic>> updateCibilAnalysis(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final res = await ApiClient.put(
      '/api/v1/admin/cibil/analyses/${Uri.encodeComponent(id)}',
      payload,
    );
    if (res is Map && res['analysis'] is Map) {
      return (res['analysis'] as Map).cast<String, dynamic>();
    }
    return {'success': true};
  }

  Future<String> createCibilExcelDownloadUrl(String id) async {
    final res = await ApiClient.post(
      '/api/v1/admin/cibil/analyses/${Uri.encodeComponent(id)}/excel-link',
      {},
    );
    if (res is Map && res['url'] != null) {
      final path = res['url'].toString();
      if (path.startsWith('http://') || path.startsWith('https://')) return path;
      return '${ApiClient.baseUrl}$path';
    }
    throw ApiException('Could not generate CIBIL Excel download link.');
  }

  Future<void> deleteCibilAnalysis(String id) async {
    await ApiClient.delete('/api/v1/admin/cibil/analyses/${Uri.encodeComponent(id)}');
  }
}
