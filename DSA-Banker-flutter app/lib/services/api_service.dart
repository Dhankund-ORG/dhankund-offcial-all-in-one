import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

/// Returns a message that is safe to show to end users.
/// Server-side validation messages (ApiException) are shown as-is; any other
/// error (network, timeout, unexpected exception) is hidden behind a generic message.
String friendlyErrorMessage(Object error) {
  if (error is ApiException) {
    final m = error.message.trim();
    if (m.isNotEmpty) return m;
  }
  return 'Something went wrong. Please try again.';
}

class ApiClient {
  static String baseUrl = '';
  static String? token;
  static String? refreshToken;
  static String? currentUserId;
  static String? currentUserEmail;
  static String? currentUserRole;
  static String? currentUserName;
  static String? currentUserMobile;
  static Future<bool>? _refreshInFlight;

  static void init() {
    var url = (dotenv.env['API_BASE_URL'] ?? dotenv.env['CLOUDFLARE_API_BASE_URL'] ?? '').trim();
    if (url.isEmpty) { url = 'https://api.dhankund.com'; }
    if (url.endsWith('/')) { url = url.substring(0, url.length - 1); }
    baseUrl = url;
  }

  static Future<void> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString('dsa_session_token');
      refreshToken = prefs.getString('dsa_session_refresh_token');
      currentUserId = prefs.getString('dsa_session_uid');
      currentUserEmail = prefs.getString('dsa_session_email');
      currentUserRole = prefs.getString('dsa_session_role');
      currentUserName = prefs.getString('dsa_session_name');
      currentUserMobile = prefs.getString('dsa_session_mobile');
    } catch (_) {}
  }

  static Future<void> saveSession(String t, String uid, String email, String role, String name, [String mobile = '', String? rt]) async {
    token = t;
    if (rt != null) refreshToken = rt;
    currentUserId = uid; currentUserEmail = email; currentUserRole = role; currentUserName = name; currentUserMobile = mobile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('dsa_session_token', t);
      if (rt != null) {
        await prefs.setString('dsa_session_refresh_token', rt);
      }
      await prefs.setString('dsa_session_uid', uid);
      await prefs.setString('dsa_session_email', email);
      await prefs.setString('dsa_session_role', role);
      await prefs.setString('dsa_session_name', name);
      await prefs.setString('dsa_session_mobile', mobile);
    } catch (_) {}
  }

  static Future<void> clearSession() async {
    token = null; refreshToken = null; currentUserId = null; currentUserEmail = null; currentUserRole = null; currentUserName = null; currentUserMobile = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('dsa_session_token');
      await prefs.remove('dsa_session_refresh_token');
      await prefs.remove('dsa_session_uid');
      await prefs.remove('dsa_session_email');
      await prefs.remove('dsa_session_role');
      await prefs.remove('dsa_session_name');
      await prefs.remove('dsa_session_mobile');
    } catch (_) {}
  }

  static bool isTokenExpiredOrExpiring(String? jwt, {Duration buffer = const Duration(minutes: 5)}) {
    if (jwt == null || jwt.isEmpty) return true;
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return true;
      var payloadStr = parts[1].replaceAll('-', '+').replaceAll('_', '/');
      while (payloadStr.length % 4 != 0) {
        payloadStr += '=';
      }
      final payload = jsonDecode(utf8.decode(base64Decode(payloadStr)));
      if (payload is Map && payload['exp'] != null) {
        final expSeconds = (payload['exp'] as num).toInt();
        final expTime = DateTime.fromMillisecondsSinceEpoch(expSeconds * 1000, isUtc: true);
        return DateTime.now().toUtc().add(buffer).isAfter(expTime);
      }
    } catch (_) {
      return true;
    }
    return false;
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
          final data = jsonDecode(res.body);
          if (data is Map && data['token'] is String && (data['token'] as String).isNotEmpty) {
            final user = (data['user'] is Map) ? (data['user'] as Map).cast<String, dynamic>() : const <String, dynamic>{};
            await saveSession(
              data['token'].toString(),
              user['id']?.toString() ?? currentUserId ?? '',
              user['email']?.toString() ?? currentUserEmail ?? '',
              user['role']?.toString() ?? currentUserRole ?? '',
              user['name']?.toString() ?? currentUserName ?? '',
              user['mobile']?.toString() ?? currentUserMobile ?? '',
              data['refreshToken']?.toString() ?? rt,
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

  /// Ensures the stored session token is fresh before entering the authenticated app.
  /// Returns `true` if a valid session exists (or offline with unexpired token),
  /// `false` only when the server explicitly rejects the session and refresh fails.
  static Future<bool> ensureFreshSession() async {
    if (token == null || token!.isEmpty) return false;
    if (isTokenExpiredOrExpiring(token)) {
      final refreshed = await tryRefreshToken();
      if (refreshed) return true;
      // If local JWT already passed its exp and refresh failed, session is expired.
      if (isTokenExpiredOrExpiring(token, buffer: Duration.zero)) return false;
    }
    try {
      await get('/api/v1/auth/me');
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        final refreshed = await tryRefreshToken();
        return refreshed;
      }
      return true;
    } catch (_) {
      // Network/offline error: do not falsely lock out if token isn't expired locally.
      return !isTokenExpiredOrExpiring(token, buffer: Duration.zero);
    }
  }

  static Map<String, String> headers() {
    return { 'Content-Type': 'application/json', if (token != null) 'Authorization': 'Bearer ' + token! };
  }

  static dynamic _decode(http.Response response) {
    dynamic data;
    try { data = jsonDecode(response.body); } catch (_) { data = response.body; }
    if (response.statusCode >= 200 && response.statusCode < 300) return data;
    final message = (data is Map && data['error'] != null) ? data['error'].toString() : 'Request failed (' + response.statusCode.toString() + ')';
    throw ApiException(message, statusCode: response.statusCode);
  }

  static Future<dynamic> _request(String method, String path, {Object? body, bool allowRefresh = true}) async {
    final uri = Uri.parse(baseUrl + path);
    final h = headers();
    http.Response response;
    if (method == 'GET') { response = await http.get(uri, headers: h); }
    else if (method == 'DELETE') { response = await http.delete(uri, headers: h, body: body == null ? null : jsonEncode(body)); }
    else if (method == 'POST') { response = await http.post(uri, headers: h, body: body == null ? null : jsonEncode(body)); }
    else if (method == 'PUT') { response = await http.put(uri, headers: h, body: body == null ? null : jsonEncode(body)); }
    else { response = await http.patch(uri, headers: h, body: body == null ? null : jsonEncode(body)); }
    if (response.statusCode == 401 && allowRefresh && !path.startsWith('/api/v1/auth/')) {
      final refreshed = await tryRefreshToken();
      if (refreshed) {
        return _request(method, path, body: body, allowRefresh: false);
      }
    }
    return _decode(response);
  }

  static Future<dynamic> get(String path) => _request('GET', path);
  static Future<dynamic> post(String path, Map<String, dynamic> body) => _request('POST', path, body: body);
  static Future<dynamic> put(String path, Map<String, dynamic> body) => _request('PUT', path, body: body);
  static Future<dynamic> patch(String path, Map<String, dynamic> body) => _request('PATCH', path, body: body);
  static Future<dynamic> delete(String path) => _request('DELETE', path);
}

List<Map<String, dynamic>> _asList(dynamic data) {
  if (data is List) return data.map((e) => (e as Map).cast<String, dynamic>()).toList();
  return [];
}

class ApiService {
  Future<Map<String, dynamic>> signup({required String email, required String password, required String role, String name = '', String mobile = ''}) async {
    final data = await ApiClient.post('/api/v1/auth/signup', {'email': email, 'password': password, 'role': role, 'name': name, 'mobile': mobile}) as Map<String, dynamic>;
    final t = data['token'] as String? ?? '';
    final rt = data['refreshToken'] as String?;
    final user = (data['user'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    await ApiClient.saveSession(t, user['id']?.toString() ?? '', user['email']?.toString() ?? '', user['role']?.toString() ?? '', user['name']?.toString() ?? '', user['mobile']?.toString() ?? '', rt);
    return user;
  }

  Future<Map<String, dynamic>> login({required String email, required String password}) async {
    final data = await ApiClient.post('/api/v1/auth/login', {'email': email, 'password': password}) as Map<String, dynamic>;
    final t = data['token'] as String? ?? '';
    final rt = data['refreshToken'] as String?;
    final user = (data['user'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    await ApiClient.saveSession(t, user['id']?.toString() ?? '', user['email']?.toString() ?? '', user['role']?.toString() ?? '', user['name']?.toString() ?? '', user['mobile']?.toString() ?? '', rt);
    return user;
  }

  Future<void> logout() async { try { await ApiClient.post('/api/v1/auth/logout', const {}); } catch (_) {} await ApiClient.clearSession(); }
  Future<Map<String, dynamic>?> me() async { final data = await ApiClient.get('/api/v1/auth/me'); if (data is Map) return data.cast<String, dynamic>(); return null; }

  Future<Map<String, dynamic>> fetchMyProfile() async { final data = await ApiClient.get('/api/v1/me/profile'); return (data as Map).cast<String, dynamic>(); }
  Future<void> updateProfile(Map<String, dynamic> patch) async { await ApiClient.put('/api/v1/me/profile', patch); }
  // The app-lock PIN is stored hashed in D1, so it survives a reinstall or a new phone.
  Future<void> setMpin(String mpin) async { await ApiClient.post('/api/v1/me/mpin', {'mpin': mpin}); }
  Future<bool> verifyMpin(String mpin) async {
    final data = await ApiClient.post('/api/v1/me/mpin/verify', {'mpin': mpin});
    return data is Map && data['valid'] == true;
  }
  Future<void> clearMpin() async { await ApiClient.delete('/api/v1/me/mpin'); }
  Future<Map<String, dynamic>> submitKyc({required String pan, required String aadhaar, String docUrl = ''}) async {
    final data = await ApiClient.post('/api/v1/me/kyc', {'pan': pan, 'aadhaar': aadhaar, 'docUrl': docUrl});
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }
  Future<void> submitBank({required String holderName, required String bankName, required String accountNumber, required String ifsc, String proofUrl = ''}) async { await ApiClient.post('/api/v1/me/bank', {'holderName': holderName, 'bankName': bankName, 'accountNumber': accountNumber, 'ifsc': ifsc, 'proofUrl': proofUrl}); }

  Future<void> submitRegistration({required String role, required Map<String, dynamic> details}) async {
    await ApiClient.post('/api/v1/registrations', {'role': role, 'details': details});
    if (ApiClient.token != null) {
      await ApiClient.saveSession(ApiClient.token!, ApiClient.currentUserId ?? '', ApiClient.currentUserEmail ?? '', role, ApiClient.currentUserName ?? '', details['mobile']?.toString() ?? ApiClient.currentUserMobile ?? '');
    }
  }

  Future<List<Map<String, dynamic>>> fetchMyLoans() async { final data = await ApiClient.get('/api/v1/me/loans'); return _asList(data); }
  Future<void> createLoan(Map<String, dynamic> body) async { await ApiClient.post('/api/v1/loans', body); }

  Future<List<Map<String, dynamic>>> fetchMyReferrals() async { final data = await ApiClient.get('/api/v1/me/referrals'); return _asList(data); }
  Future<void> createReferral({required String friendName, required String friendMobile, String? friendEmail, required String relationship, required String loanType, required String estimatedAmount, required bool consentGiven, String? documentUrl, String status = 'Invited'}) async {
    await ApiClient.post('/api/v1/referrals', {'friend_name': friendName, 'friend_mobile': friendMobile, 'friend_email': friendEmail, 'relationship': relationship, 'loan_type': loanType, 'estimated_amount': estimatedAmount, 'document_url': documentUrl, 'consent_given': consentGiven, 'status': status});
  }

  Future<List<Map<String, dynamic>>> fetchNewsFeed() async { final data = await ApiClient.get('/api/v1/news-feed'); return _asList(data); }
  Future<void> createNewsFeedPost({required String content, String? imageUrl}) async { await ApiClient.post('/api/v1/news-feed', {'content': content, 'imageUrl': imageUrl}); }
  Future<void> deleteNewsFeedPost(String id) async { await ApiClient.delete('/api/v1/news-feed/' + id); }
  Future<void> toggleNewsFeedLike(String id) async { await ApiClient.patch('/api/v1/news-feed/' + id + '/like', {}); }
  Future<Map<String, dynamic>> addNewsFeedComment(String id, String text) async {
    final res = await ApiClient.post('/api/v1/news-feed/' + id + '/comments', {'text': text});
    return (res is Map<String, dynamic>) ? res : {};
  }
  Future<List<Map<String, dynamic>>> fetchBankerSharedFiles() async {
    final data = await ApiClient.get('/api/v1/banker/shared-files');
    return _asList(data);
  }
  Future<void> updateBankerSharedFileStatus(String id, String status, {String? remarks}) async {
    await ApiClient.patch('/api/v1/banker/shared-files/' + id + '/status', {
      'status': status,
      if (remarks != null) 'banker_remarks': remarks,
    });
  }

  Future<List<Map<String, dynamic>>> fetchStatuses() async { final data = await ApiClient.get('/api/v1/statuses'); return _asList(data); }
  Future<void> createStatus({required String text, int gradientIndex = 0, String? mediaUrl, String mediaType = 'text'}) async { await ApiClient.post('/api/v1/statuses', {'text': text, 'gradientIndex': gradientIndex, 'mediaUrl': mediaUrl, 'mediaType': mediaType}); }
  Future<void> deleteStatus(String id) async { await ApiClient.delete('/api/v1/statuses/' + id); }

  Future<List<Map<String, dynamic>>> fetchAdminPosts() async { final data = await ApiClient.get('/api/v1/admin-posts'); return _asList(data); }
  Future<void> createAdminPost({required String title, required String content, String? imageUrl}) async { await ApiClient.post('/api/v1/admin-posts', {'title': title, 'content': content, 'imageUrl': imageUrl}); }
  Future<void> deleteAdminPost(String id) async { await ApiClient.delete('/api/v1/admin-posts/' + id); }

  Future<List<Map<String, dynamic>>> fetchDirectory(String role) async { final data = await ApiClient.get('/api/v1/directory?role=' + role); return _asList(data); }
  Future<List<Map<String, dynamic>>> fetchBankPolicies() async { final data = await ApiClient.get('/api/v1/bank-policies'); return _asList(data); }
  Future<List<Map<String, dynamic>>> fetchBanners() async { final data = await ApiClient.get('/api/v1/banners'); return _asList(data); }
  Future<Map<String, dynamic>> submitInsuranceApplication(Map<String, dynamic> body) async {
    final res = await ApiClient.post('/api/v1/insurance-applications', body);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<void> registerDevice(String token, {String? platform}) async { await ApiClient.post('/api/v1/devices', {'token': token, 'platform': platform}); }

  Future<Map<String, dynamic>> fetchNotifications({int limit = 40}) async {
    final res = await ApiClient.get('/api/v1/notifications?limit=$limit');
    if (res is Map) return res.cast<String, dynamic>();
    return {'notifications': [], 'unreadCount': 0, 'pendingActions': []};
  }

  Future<void> markNotificationRead(String id) async {
    await ApiClient.patch('/api/v1/notifications/$id/read', const {});
  }

  Future<void> markAllNotificationsRead() async {
    await ApiClient.post('/api/v1/notifications/read-all', const {});
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    return (await ApiClient.post('/api/v1/auth/forgot-password', {'email': email}) as Map<String, dynamic>).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> verifyOtp(String email, String otp) async {
    return (await ApiClient.post('/api/v1/auth/verify-otp', {'email': email, 'otp': otp}) as Map<String, dynamic>).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> resetPassword(String resetToken, String newPassword) async {
    return (await ApiClient.post('/api/v1/auth/reset-password', {'reset_token': resetToken, 'new_password': newPassword}) as Map<String, dynamic>).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>?> fetchMyBankPolicy() async {
    final res = await ApiClient.get('/api/v1/banker/my-policy');
    if (res is Map && res['policy'] != null) {
      return (res['policy'] as Map).cast<String, dynamic>();
    }
    return null;
  }

  Future<Map<String, dynamic>> fetchMyBankPolicyBundle() async {
    final res = await ApiClient.get('/api/v1/banker/my-policy');
    if (res is Map) {
      return res.cast<String, dynamic>();
    }
    return {};
  }

  Future<Map<String, dynamic>> submitBankerPolicy(Map<String, dynamic> body) async {
    final res = await ApiClient.post('/api/v1/banker/policy', body);
    if (res is Map) return res.cast<String, dynamic>();
    return {'success': true};
  }

  Future<List<Map<String, dynamic>>> fetchBankCodes() async {
    final res = await ApiClient.get('/api/v1/bank-codes');
    if (res is List) {
      return res.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchActivePromoVideo() async {
    final res = await ApiClient.get('/api/v1/promo-video');
    if (res is Map && res['video'] is Map) {
      return (res['video'] as Map).cast<String, dynamic>();
    }
    return null;
  }

  Future<String> askLoanAiChatbot(String message, {String lang = 'en'}) async {
    final res = await ApiClient.post('/api/v1/ai/loan-chat', {
      'message': message,
      'lang': lang,
    });
    if (res is Map && res['reply'] != null) {
      return res['reply'].toString();
    }
    return '';
  }

  static String? resolveMediaUrl(dynamic raw) {
    if (raw == null) return null;
    final trimmed = raw.toString().trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${ApiClient.baseUrl}$trimmed';
    }
    return '${ApiClient.baseUrl}/api/v1/download/${Uri.encodeComponent(trimmed)}';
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
}
