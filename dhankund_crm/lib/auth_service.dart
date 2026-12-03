import 'api_service.dart';

class AuthService {
  final ApiService _api = ApiService();

  Future<String?> login(String email, String password) async {
    try {
      final user = await _api.login(email: email, password: password);
      final role = (user['role'] ?? '').toString();
      if (role != 'admin' && role != 'staff') {
        await _api.logout();
        return 'This console is for admin and staff accounts only.';
      }
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Login failed. Please try again.';
    }
  }

  Future<void> logout() async {
    await _api.logout();
  }
}
