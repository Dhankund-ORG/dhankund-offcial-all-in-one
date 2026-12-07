import 'package:flutter/material.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/presentation/auth/auth_screen.dart';
import 'package:my_flutter_app/presentation/shared/new_home_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/profession_selection_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/dsa_form_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_form_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/builder_broker_form_screen.dart';
import 'package:my_flutter_app/presentation/auth/biometric_auth_wrapper.dart';

class RootWrapper extends StatelessWidget {
  const RootWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final loggedIn = ApiClient.token != null && ApiClient.token!.isNotEmpty;
    if (!loggedIn) {
      BiometricAuthWrapper.authenticatedThisSession = false;
      return const AuthScreen();
    }
    return const ProfileCheckWrapper();
  }
}

Widget resolvePostAuthDestination(Map<String, dynamic>? profile, String? cachedRole) {
  final role = ((profile?['role'] ?? cachedRole) ?? '').toString().trim().toLowerCase();
  final profileCompleted = profile?['profileCompleted'] == true;

  if (profileCompleted || role == 'admin' || role == 'staff' || role == 'customer') {
    return const NewHomeScreen();
  }
  if (role == 'dsa') {
    return const DsaFormScreen();
  }
  if (role == 'banker' || role.contains('bank')) {
    return const BankerFormScreen();
  }
  if (role == 'connector' || role == 'partner' || role == 'builder' || role == 'broker') {
    return const BuilderBrokerFormScreen(role: 'Partner');
  }
  return const ProfessionSelectionScreen();
}

class ProfileCheckWrapper extends StatelessWidget {
  const ProfileCheckWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return BiometricAuthWrapper(
      child: FutureBuilder<Widget>(
        future: _resolveDestination(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return snapshot.data ?? const ProfessionSelectionScreen();
        },
      ),
    );
  }

  Future<Widget> _resolveDestination() async {
    await ApiClient.ensureFreshSession();
    try {
      final profile = await ApiService().fetchMyProfile();
      return resolvePostAuthDestination(profile, ApiClient.currentUserRole);
    } catch (_) {
      if (ApiClient.currentUserRole != null && ApiClient.currentUserRole!.isNotEmpty) {
        return const NewHomeScreen();
      }
      return const ProfessionSelectionScreen();
    }
  }
}
