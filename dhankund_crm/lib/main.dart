import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'api_service.dart';
import 'theme/app_theme.dart';
import 'theme/crm_theme_controller.dart';
import 'utils/responsive_utils.dart';
import 'screens/dashboard_layout.dart';
import 'screens/login_screen.dart';

class _CrmScrollBehavior extends MaterialScrollBehavior {
  const _CrmScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: 'config.env');
  } catch (_) {}
  ApiClient.init();
  await ApiClient.loadSession();
  await CrmThemeController.loadSavedTheme();
  runApp(const DhankundCrmApp());
}

class DhankundCrmApp extends StatelessWidget {
  const DhankundCrmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CrmThemePreset>(
      valueListenable: CrmThemeController.current,
      builder: (context, preset, _) {
        return MaterialApp(
          title: 'Dhankund CRM Control Center',
          theme: AppTheme.buildThemeData(preset),
          scrollBehavior: const _CrmScrollBehavior(),
          debugShowCheckedModeBanner: false,
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            if (!ResponsiveUtils.isMobile(context)) return child;
            final baseTheme = Theme.of(context);
            return Theme(
              data: baseTheme.copyWith(
                dialogTheme: baseTheme.dialogTheme.copyWith(
                  insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                ),
                visualDensity: VisualDensity.standard,
              ),
              child: child,
            );
          },
          home: const AuthGate(),
        );
      },
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late Future<Map<String, dynamic>?> _session;

  @override
  void initState() {
    super.initState();
    ApiClient.onSessionExpired = _onSignedOut;
    _session = _resolveSession();
  }

  @override
  void dispose() {
    if (ApiClient.onSessionExpired == _onSignedOut) {
      ApiClient.onSessionExpired = null;
    }
    super.dispose();
  }

  Future<Map<String, dynamic>?> _resolveSession() async {
    final token = ApiClient.token;
    if (token == null || token.isEmpty) return null;
    try {
      final user = await ApiService().me();
      if (user != null) {
        final role = (user['role'] ?? '').toString();
        if (role == 'admin' || role == 'staff') return user;
      }
      await ApiClient.clearSession();
    } on ApiException catch (e) {
      final message = e.message.toLowerCase();
      final isAuthFailure = e.statusCode == 401 ||
          e.statusCode == 403 ||
          message.contains('(401)') ||
          message.contains('(403)') ||
          message.contains('unauthorized') ||
          message.contains('forbidden') ||
          message.contains('invalid or expired');
      if (!isAuthFailure) {
        // A network hiccup or a 5xx must not destroy a valid session.
        return _cachedUser();
      }
      await ApiClient.clearSession();
    } catch (_) {
      return _cachedUser();
    }
    return null;
  }

  Map<String, dynamic>? _cachedUser() {
    final role = ApiClient.currentUserRole;
    if (role != 'admin' && role != 'staff') return null;
    return {
      'id': ApiClient.currentUserId,
      'role': role,
      'name': 'Administrator',
      'email': '',
    };
  }

  void _onLoggedIn() {
    setState(() {
      _session = _resolveSession();
    });
  }

  void _onSignedOut() {
    if (!mounted) return;
    setState(() {
      _session = Future<Map<String, dynamic>?>.value(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: _session,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.data != null) {
          return DashboardLayout(
            user: snapshot.data,
            onSignedOut: _onSignedOut,
          );
        }
        return LoginScreen(onLogin: _onLoggedIn);
      },
    );
  }
}
