import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';
import 'package:my_flutter_app/services/auth_service.dart';
import 'package:my_flutter_app/services/cloudflare_r2_service.dart';
import 'package:my_flutter_app/presentation/auth/welcome_screen.dart';
import 'package:my_flutter_app/presentation/shared/edit_profile_screen.dart';
import 'package:my_flutter_app/presentation/shared/about_us_screen.dart';
import 'package:my_flutter_app/presentation/shared/code_list_screen.dart';
import 'package:my_flutter_app/presentation/shared/manage_banners_screen.dart' as manage_banners;
import 'package:my_flutter_app/presentation/b2b_network/banker_policy_upload_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_new_customers_screen.dart';

String formatPartnerSinceDate(dynamic dateVal) {
  if (dateVal == null || dateVal.toString().trim().isEmpty) return '--';
  final raw = dateVal.toString().trim();
  try {
    final dt = DateTime.parse(raw).toLocal();
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return '$dd-$mm-$yyyy';
  } catch (_) {
    return raw;
  }
}

class MyProfileScreen extends StatefulWidget {
  final VoidCallback? onProfileUpdated;
  const MyProfileScreen({super.key, this.onProfileUpdated});

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

Future<Uint8List?> pickImageBytesFromDevice() async {
  final file = await FilePicker.pickFile(
    type: FileType.image,
  );
  if (file == null) return null;
  final read = await file.readAsBytes();
  if (read.isEmpty) {
    throw Exception("Could not read image file bytes.");
  }
  return read;
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  bool _isUploading = false;
  Map<String, dynamic> _profile = {};
  Map<String, dynamic>? _myBankPolicy;
  bool _isLoading = true;
  String? _loadError;
  final _api = ApiService();

  bool _isBiometricEnabled = false;

  bool _isBankerProfile([Map<String, dynamic>? profileData]) {
    final p = profileData ?? _profile;
    final role = (p['role'] ?? p['partnerType'] ?? p['partner_type'] ?? ApiClient.currentUserRole ?? '').toString().toLowerCase();
    return role.contains('bank');
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadLocalPreferences();
  }

  Future<void> _loadLocalPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() {
          _isBiometricEnabled = prefs.getBool('biometric_enabled') ?? false;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadProfile() async {
    try {
      final p = await _api.fetchMyProfile();
      Map<String, dynamic>? bankPol;
      String? policyErr;
      if (_isBankerProfile(p)) {
        try {
          bankPol = await _api.fetchMyBankPolicy();
        } catch (e) {
          policyErr = friendlyErrorMessage(e);
        }
      }
      if (mounted) {
        setState(() {
          _profile = p;
          if (bankPol != null || policyErr == null) {
            _myBankPolicy = bankPol;
          }
          _loadError = policyErr;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = friendlyErrorMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _openBankerPolicyForm() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => BankerPolicyUploadScreen(initialProfile: _profile),
      ),
    );
    if (updated == true) {
      _loadProfile();
    }
  }

  void _onAvatarTapped() {
    if (_isUploading) return;
    final currentUrl = (_profile['profilePictureUrl'] ?? '').toString();
    if (currentUrl.isEmpty) {
      _pickAndUploadImage();
      return;
    }
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.visibility_outlined, color: Color(0xFF093A7A)),
                title: const Text('View Profile Photo', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  showDialog(
                    context: context,
                    builder: (_) => Dialog(
                      backgroundColor: Colors.black,
                      insetPadding: const EdgeInsets.all(16),
                      child: Stack(
                        children: [
                          InteractiveViewer(child: Image.network(currentUrl, fit: BoxFit.contain)),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: IconButton(
                              icon: const Icon(Icons.close, color: Colors.white),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.crop_rotate, color: Color(0xFF093A7A)),
                title: const Text('Change, Crop & Edit Photo', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadImage();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage() async {
    try {
      final rawBytes = await pickImageBytesFromDevice();
      if (rawBytes == null) return;

      if (!mounted) return;
      final croppedBytes = await Navigator.push<Uint8List?>(
        context,
        MaterialPageRoute(
          builder: (context) => ImageCropScreen(initialBytes: rawBytes),
        ),
      );

      if (croppedBytes == null) return;

      setState(() => _isUploading = true);
      final downloadUrl = await CloudflareR2Service().uploadFile(
        bytes: croppedBytes,
        folderPath: 'profile_pictures',
        extension: 'png',
      );

      if (downloadUrl == null) {
        throw Exception("Failed to upload image to cloud storage. Please try again.");
      }

      await _api.updateProfile({'profilePictureUrl': downloadUrl});

      if (mounted) {
        setState(() {
          _profile['profilePictureUrl'] = downloadUrl;
        });
        widget.onProfileUpdated?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF27AE60),
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text('Profile picture updated successfully!'),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text('Failed to update profile picture: ' + friendlyErrorMessage(e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String _formatSinceDate(dynamic dateVal) => formatPartnerSinceDate(dateVal);

  void _showLanguagePickerSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => ValueListenableBuilder<String>(
        valueListenable: AppLocaleController.current,
        builder: (ctx, activeLang, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AppLocaleController.pick('Select App Language', 'ऐप की भाषा चुनें'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF093A7A)),
                ),
                const SizedBox(height: 6),
                Text(
                  AppLocaleController.pick(
                    'Switch between English and Hindi across the app instantly.',
                    'पूरे ऐप को तुरंत अंग्रेज़ी या हिंदी में चलाएँ।',
                  ),
                  style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                ),
                const SizedBox(height: 14),
                RadioListTile<String>(
                  value: 'en',
                  groupValue: activeLang,
                  activeColor: const Color(0xFF093A7A),
                  title: const Text('English', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Use app in English'),
                  onChanged: (val) async {
                    if (val != null) {
                      await AppLocaleController.setLanguage(val);
                      if (ctx.mounted) Navigator.pop(ctx);
                    }
                  },
                ),
                const Divider(height: 1),
                RadioListTile<String>(
                  value: 'hi',
                  groupValue: activeLang,
                  activeColor: const Color(0xFF093A7A),
                  title: const Text('हिन्दी (Hindi)', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('ऐप को हिंदी भाषा में चलाएँ'),
                  onChanged: (val) async {
                    if (val != null) {
                      await AppLocaleController.setLanguage(val);
                      if (ctx.mounted) Navigator.pop(ctx);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showUpdateMpinDialog() {
    final newPinController = TextEditingController();
    final confirmPinController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.lock_reset, color: Color(0xFF093A7A)),
            SizedBox(width: 8),
            Text('Update MPIN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Create a 4-digit security PIN to quickly and securely unlock your Dhankund app.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: newPinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'New 4-Digit MPIN',
                  prefixIcon: const Icon(Icons.pin, color: Color(0xFF093A7A)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) {
                  if (val == null || val.length != 4) return 'Please enter 4 digits';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmPinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Confirm New MPIN',
                  prefixIcon: const Icon(Icons.check, color: Color(0xFF093A7A)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (val) {
                  if (val != newPinController.text) return 'PIN does not match';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                // Saved hashed in D1, not in plain text on the phone: a reinstall or a
                // new device keeps the PIN, and the device never holds it in the clear.
                try {
                  await ApiService().setMpin(newPinController.text);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not save MPIN. ' + friendlyErrorMessage(e))),
                    );
                  }
                  return;
                }
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF27AE60),
                      content: Text('MPIN updated successfully! Use this to open app.'),
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF093A7A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Update PIN', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleBiometric(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometric_enabled', value);
    setState(() {
      _isBiometricEnabled = value;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(value ? 'Biometric authentication enabled' : 'Biometric authentication disabled'),
          duration: const Duration(seconds: 1),
        ),
      );
    }
  }

  void _showFaqsDialog() {
    final faqs = [
      {'q': 'What loan services does Dhankund offer?', 'a': 'Dhankund offers Personal Loans, Business Loans, Home Loans, Loan Against Property (LAP), Commercial Vehicle Loans, and Loan Transfers with top banks and NBFCs.'},
      {'q': 'How quickly are referrals and payouts processed?', 'a': 'Once your referred client completes loan disbursal, payout commission is automatically approved and credited to your verified bank account.'},
      {'q': 'How do I complete KYC & Bank details?', 'a': 'Open My Earnings or your profile, submit your PAN, Aadhaar and a document, then add your bank account. An admin verifies the KYC details before payouts unlock.'},
      {'q': 'Is my data secure with Dhankund?', 'a': 'Yes, Dhankund utilizes encrypted Cloudflare edge storage and secure authentication ensuring complete privacy of all financial records.'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.help_outline, color: Color(0xFF093A7A)),
                  SizedBox(width: 8),
                  Text('Frequently Asked Questions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF093A7A))),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  itemCount: faqs.length,
                  separatorBuilder: (_, __) => const Divider(height: 16),
                  itemBuilder: (context, i) => ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(faqs[i]['q']!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black87)),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(faqs[i]['a']!, style: const TextStyle(fontSize: 13, color: Colors.black54, height: 1.4)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHelpSupportDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            const Text('Dhankund Help & Support', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF093A7A))),
            const SizedBox(height: 6),
            const Text('We are available 24x7 to assist you with loan queries and technical help.', style: TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 20),
            ListTile(
              leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.email_outlined, color: Colors.blue)),
              title: const Text('Email Support', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('info@dhankund.com'),
              onTap: () async {
                final uri = Uri.parse('mailto:info@dhankund.com?subject=Support%20Request%20-%20Dhankund%20App');
                if (await canLaunchUrl(uri)) launchUrl(uri);
              },
            ),
            ListTile(
              leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFF27AE60).withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.phone_outlined, color: Color(0xFF27AE60))),
              title: const Text('Customer Helpline', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('+91 91799 99999 / +91 98260 00000'),
              onTap: () async {
                final uri = Uri.parse('tel:+919179999999');
                if (await canLaunchUrl(uri)) launchUrl(uri);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _inviteFriends() {
    final customId = _profile['customerId'] ?? _profile['partnerId'] ?? _profile['customId'] ?? 'DK100';
    final inviteText = 'Apply for instant loans and track financial services on Dhankund Global App! Use my referral code: $customId. Download here: https://dhankund.com/app';
    Clipboard.setData(ClipboardData(text: inviteText));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF093A7A),
        content: Row(
          children: [
            Icon(Icons.share, color: Colors.white),
            SizedBox(width: 8),
            Expanded(child: Text('Invitation link and referral code copied! Share with friends.')),
          ],
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) => Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF093A7A)))
          : RefreshIndicator(
              color: const Color(0xFF093A7A),
              onRefresh: _loadProfile,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    _buildHeader(context),
                    if (_loadError != null)
                      Container(
                        margin: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Could not sync latest profile data: $_loadError',
                                style: TextStyle(color: Colors.red.shade800, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(onPressed: _loadProfile, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    if (_isBankerProfile()) ...[
                      const SizedBox(height: 20),
                      _buildBankerPolicySection(),
                    ],
                    const SizedBox(height: 20),
                    _buildFullDetailsSection(),
                    const SizedBox(height: 20),
                    _buildPersonalDetailsSection(),
                    const SizedBox(height: 20),
                    _buildOtherSection(),
                    const SizedBox(height: 20),
                    _buildAccountStatsSection(),
                    const SizedBox(height: 24),
                    _buildLogoutButton(context),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final name = (_profile['name'] ?? ApiClient.currentUserName ?? 'User Name').toString();
    final role = (_profile['role'] ?? ApiClient.currentUserRole ?? 'Partner').toString();
    final isCustomer = role.toLowerCase().contains('customer');

    final String idLabel = isCustomer ? AppLocaleController.tr('customer_id') : AppLocaleController.tr('partner_id');
    final String sinceLabel = isCustomer ? AppLocaleController.tr('customer_since') : AppLocaleController.tr('partner_since');

    final String uniqueId = isCustomer
        ? (_profile['customerId'] ?? _profile['customId'] ?? 'CUST-100234').toString()
        : (_profile['partnerId'] ?? _profile['customId'] ?? 'DK-PTR-100234').toString();

    final String sinceDate = _formatSinceDate(_profile['sinceDate'] ?? _profile['createdAt']);
    final profilePicUrl = _profile['profilePictureUrl'] as String?;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        children: [
          // Top action bar (bold "My Profile" already lives in top AppBar)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ElevatedButton.icon(
                onPressed: () async {
                  final updated = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => EditProfileScreen(
                        fullData: _profile,
                        collectionName: '',
                        uid: ApiClient.currentUserId ?? _profile['id']?.toString() ?? '',
                      ),
                    ),
                  );
                  if (updated == true) {
                    _loadProfile();
                    widget.onProfileUpdated?.call();
                  }
                },
                icon: const Icon(Icons.edit, size: 16, color: Colors.white),
                label: Text(
                  AppLocaleController.tr('edit_profile'),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF093A7A),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Profile Picture with Camera Badge
          GestureDetector(
            onTap: _isUploading ? null : _onAvatarTapped,
            child: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF093A7A).withOpacity(0.2), width: 3),
                  ),
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor: const Color(0xFFF1F5F9),
                    backgroundImage: (profilePicUrl != null && profilePicUrl.isNotEmpty)
                        ? NetworkImage(profilePicUrl)
                        : null,
                    child: (profilePicUrl == null || profilePicUrl.isEmpty)
                        ? const Icon(Icons.person, size: 54, color: Color(0xFF093A7A))
                        : null,
                  ),
                ),
                if (_isUploading)
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                      child: const Center(child: CircularProgressIndicator(color: Colors.white)),
                    ),
                  ),
                if (!_isUploading)
                  Positioned(
                    bottom: 2,
                    right: 2,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(
                        color: Color(0xFF093A7A),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // User Name
          Text(
            name,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF1A1D1F)),
          ),
          const SizedBox(height: 6),

          // Role Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF093A7A).withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              role.toUpperCase(),
              style: const TextStyle(color: Color(0xFF093A7A), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8),
            ),
          ),
          const SizedBox(height: 18),

          // 4. Role-Specific ID and Since Date Cards
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Text(idLabel.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              uniqueId,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF093A7A)),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: uniqueId));
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$idLabel copied!'), duration: const Duration(seconds: 1)));
                            },
                            child: const Icon(Icons.copy, size: 13, color: Color(0xFF093A7A)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Text(sinceLabel.toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
                      const SizedBox(height: 4),
                      Text(
                        sinceDate,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF27AE60)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFullDetailsSection() {
    final mobile = (_profile['mobile'] ?? ApiClient.currentUserMobile ?? 'Not provided').toString();
    final altMobile = (_profile['alternateMobile'] ?? _profile['alternate_mobile'] ?? 'Not provided').toString();
    final email = (_profile['email'] ?? ApiClient.currentUserEmail ?? 'Not provided').toString();
    final dob = (_profile['dob'] ?? 'Not provided').toString();
    final pan = (_profile['panNumber'] ?? _profile['pan_number'] ?? _profile['kycPan'] ?? 'Not provided').toString().toUpperCase();
    final address = (_profile['address'] ?? _profile['current_address'] ?? 'Not provided').toString();
    final company = (_profile['companyName'] ?? _profile['company'] ?? 'Not provided').toString();
    final companyAddress = (_profile['companyAddress'] ?? _profile['company_address'] ?? _profile['officeAddress'] ?? 'Not provided').toString();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('FULL DETAILS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF093A7A), letterSpacing: 1)),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                _buildTile(Icons.phone_outlined, 'Mobile Number', mobile),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.phone_android_outlined, 'Alternate Mobile Number', altMobile),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.email_outlined, 'Email ID', email),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.calendar_today_outlined, 'Date of Birth', dob),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.credit_card_outlined, 'Pan Card Number', pan),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.home_outlined, 'Address', address),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.business_outlined, 'Company Name', company),
                const Divider(height: 1, indent: 60),
                _buildTile(Icons.location_city_outlined, 'Company Address', companyAddress),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalDetailsSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('PERSONAL DETAILS & SECURITY', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF093A7A), letterSpacing: 1)),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                // MPIN Update
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFF093A7A).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.pin_outlined, color: Color(0xFF093A7A), size: 20),
                  ),
                  title: const Text('MPIN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: const Text('App unlock security pin', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  trailing: ElevatedButton(
                    onPressed: _showUpdateMpinDialog,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF093A7A),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                    child: const Text('Update', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                ),
                if (!kIsWeb) ...[
                  const Divider(height: 1, indent: 60),

                  // Enable Biometric (mobile only: browsers expose no fingerprint API)
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFF27AE60).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.fingerprint, color: Color(0xFF27AE60), size: 20),
                    ),
                    title: const Text('Enable Biometric', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: Text(_isBiometricEnabled ? 'Biometric login is ON' : 'Biometric login is OFF', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    trailing: Switch(
                      value: _isBiometricEnabled,
                      activeColor: const Color(0xFF27AE60),
                      onChanged: _toggleBiometric,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtherSection() {
    final hi = AppLocaleController.isHindi;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocaleController.tr('other_preferences'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF093A7A), letterSpacing: 1),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                // App Language (English / Hindi)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFF6C5CE7).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.translate_rounded, color: Color(0xFF6C5CE7), size: 20),
                  ),
                  title: Text(AppLocaleController.tr('language'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    hi ? 'वर्तमान भाषा: हिन्दी (English / हिन्दी)' : 'Current: English (Switch to हिन्दी)',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF093A7A).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      hi ? 'हिन्दी' : 'English',
                      style: const TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  onTap: _showLanguagePickerSheet,
                ),
                const Divider(height: 1, indent: 60),

                // Code List (Dhankund Bank & NBFC Codes linked from CRM)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFF093A7A).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.qr_code_2_rounded, color: Color(0xFF093A7A), size: 20),
                  ),
                  title: Text(AppLocaleController.tr('code_list'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(AppLocaleController.tr('code_list_sub'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CodeListScreen())),
                ),
                const Divider(height: 1, indent: 60),

                // About Us (Dhankund Loan Services & Dhankund Global Private Limited)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: const Color(0xFF16A34A).withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.info_outline_rounded, color: Color(0xFF16A34A), size: 20),
                  ),
                  title: Text(AppLocaleController.tr('about_us'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(AppLocaleController.tr('about_us_sub'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutUsScreen())),
                ),
                const Divider(height: 1, indent: 60),

                // FAQs
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFF0984E3).withOpacity(0.1), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.help_outline, color: Color(0xFF0984E3), size: 20)),
                  title: Text(AppLocaleController.tr('faqs'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    hi ? 'सामान्य प्रश्न एवं उनके समाधान' : 'Frequently asked questions & solutions',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                  onTap: _showFaqsDialog,
                ),
                const Divider(height: 1, indent: 60),

                // Help & Support
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFE17055).withOpacity(0.1), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.support_agent, color: Color(0xFFE17055), size: 20)),
                  title: Text(AppLocaleController.tr('help_support'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    hi ? 'हेल्पलाइन पर संपर्क करें या info@dhankund.com पर ईमेल करें' : 'Contact helpline or email info@dhankund.com',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                  onTap: _showHelpSupportDialog,
                ),
                const Divider(height: 1, indent: 60),

                // Invite Friends
                ListTile(
                  leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFE84393).withOpacity(0.1), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.card_giftcard, color: Color(0xFFE84393), size: 20)),
                  title: Text(AppLocaleController.tr('invite_friends'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    hi ? 'धनकुंड ऐप शेयर करें और रिवॉर्ड पाएँ' : 'Share Dhankund app with peers and earn rewards',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  trailing: const Icon(Icons.share, size: 18, color: Color(0xFF093A7A)),
                  onTap: _inviteFriends,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBankerPolicySection() {
    final hasPolicy = _myBankPolicy != null && _myBankPolicy!['id'] != null;
    final status = (_myBankPolicy?['status'] ?? '').toString();
    final bankName = (_myBankPolicy?['bank_name'] ?? _profile['companyName'] ?? _profile['company'] ?? 'Your Bank').toString();
    final isApproved = status == 'approved';
    final isRejected = status == 'rejected';

    String statusLabel = 'One-Time Registration • Update Anytime';
    Color statusColor = const Color(0xFF093A7A);
    if (hasPolicy) {
      if (isApproved) {
        statusLabel = 'Approved & Active in CRM • Tap to Update';
        statusColor = const Color(0xFF16A34A);
      } else if (isRejected) {
        statusLabel = 'Changes Requested • Tap to Update & Resubmit';
        statusColor = const Color(0xFFDC2626);
      } else {
        statusLabel = 'Pending CRM Approval (App Uploaded Policy)';
        statusColor = const Color(0xFFD97706);
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'BANKER POLICY MANAGEMENT',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF093A7A), letterSpacing: 1),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF093A7A), Color(0xFF1E40AF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF093A7A).withOpacity(0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _openBankerPolicyForm,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          hasPolicy ? Icons.edit_document : Icons.policy_outlined,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Update Bank Policy',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$bankName • Upload One Pager Policy & Approved Pincodes',
                              style: const TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountStatsSection() {
    final hasPolicy = _myBankPolicy != null && _myBankPolicy!['id'] != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ACCOUNT STATUS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF093A7A), letterSpacing: 1)),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                _buildTile(
                  Icons.verified_user_outlined,
                  'KYC Verification',
                  (_profile['kycCompleted'] == true)
                      ? 'Verified'
                      : ((_profile['kycPan'] ?? '').toString().isNotEmpty ? 'In review' : 'Not submitted'),
                ),
                const Divider(height: 1, indent: 60),
                _buildTile(
                  Icons.account_balance_outlined,
                  'Bank Account Details',
                  (_profile['bankDetailsCompleted'] == true)
                      ? 'Verified & Linked'
                      : ((_profile['bankAccountNumber'] ?? '').toString().isNotEmpty ? 'In review' : 'Not Linked'),
                ),
                if (_isBankerProfile()) ...[
                  const Divider(height: 1, indent: 60),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF093A7A).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.policy_outlined, color: Color(0xFF093A7A), size: 20),
                    ),
                    title: const Text(
                      'Update Bank Policy',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: Text(
                      hasPolicy
                          ? 'Policy uploaded (${(_myBankPolicy?['status'] ?? 'pending_approval') == 'approved' ? 'Approved' : 'Pending CRM Review'}) • Tap to update'
                          : 'Fill & update your bank policies, One Pager & Approved Pincodes',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                    onTap: _openBankerPolicyForm,
                  ),
                  const Divider(height: 1, indent: 60),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF27AE60).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.person_pin_circle_outlined, color: Color(0xFF27AE60), size: 20),
                    ),
                    title: const Text(
                      'NEW CUSTOMER FOR YOU',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'Customer loan files matching your bank policy forwarded from Dhankund',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const BankerNewCustomersScreen()),
                    ),
                  ),
                ],
                if (ApiClient.currentUserRole?.toLowerCase() == 'admin' || _profile['role']?.toString().toLowerCase() == 'admin') ...[
                  const Divider(height: 1, indent: 60),
                  ListTile(
                    leading: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFF27AE60).withOpacity(0.1), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.view_carousel, color: Color(0xFF27AE60), size: 20)),
                    title: const Text('Manage Banners', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const manage_banners.ManageBannersScreen())),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(IconData icon, String label, String value) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF093A7A).withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: const Color(0xFF093A7A), size: 20),
      ),
      title: Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
      subtitle: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ElevatedButton(
        onPressed: () async {
          await AuthService().logout();
          if (context.mounted) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (context) => const WelcomeScreen()),
              (route) => false,
            );
          }
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.red,
          elevation: 0,
          side: const BorderSide(color: Colors.redAccent, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          minimumSize: const Size(double.infinity, 52),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.logout, size: 18),
            SizedBox(width: 8),
            Text('Logout Session', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class ImageCropScreen extends StatefulWidget {
  final Uint8List initialBytes;
  const ImageCropScreen({super.key, required this.initialBytes});

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  static const double _outputSide = 512;
  static const int _maxDecodeDim = 1440;

  final TransformationController _transform = TransformationController();
  final List<ui.Image> _decoded = <ui.Image>[];
  ui.Image? _originalImage;
  ui.Image? _image;
  Object? _decodeError;
  bool _isCropping = false;
  double _viewportSide = 300;
  double _zoom = 1.0;
  bool _circularGuide = true;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_syncZoomFromTransform);
    _decode(widget.initialBytes);
  }

  @override
  void dispose() {
    _transform.removeListener(_syncZoomFromTransform);
    _transform.dispose();
    for (final image in _decoded) {
      image.dispose();
    }
    super.dispose();
  }

  void _syncZoomFromTransform() {
    final s = _transform.value.getMaxScaleOnAxis().clamp(1.0, 5.0);
    if ((s - _zoom).abs() > 0.01 && mounted) {
      setState(() => _zoom = s);
    }
  }

  Future<ui.Image> _decodeBounded(Uint8List bytes) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final int w = descriptor.width;
      final int h = descriptor.height;
      int? targetWidth;
      int? targetHeight;
      if (w > _maxDecodeDim || h > _maxDecodeDim) {
        if (w >= h) {
          targetWidth = _maxDecodeDim;
        } else {
          targetHeight = _maxDecodeDim;
        }
      }
      final codec = await descriptor.instantiateCodec(
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      return frame.image;
    } catch (_) {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    }
  }

  Future<void> _decode(Uint8List bytes) async {
    try {
      final decodedImage = await _decodeBounded(bytes);
      if (!mounted) {
        decodedImage.dispose();
        return;
      }
      _decoded.add(decodedImage);
      setState(() {
        _originalImage = decodedImage;
        _image = decodedImage;
        _decodeError = null;
        _zoom = 1.0;
        _transform.value = Matrix4.identity();
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => _decodeError = err);
    }
  }

  Future<void> _pickAnotherPhoto() async {
    if (_isCropping) return;
    try {
      final nextBytes = await pickImageBytesFromDevice();
      if (nextBytes == null || !mounted) return;
      setState(() {
        _image = null;
        _decodeError = null;
      });
      await _decode(nextBytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open photo: ${friendlyErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _rotate({bool clockwise = true}) async {
    final image = _image;
    if (image == null || _isCropping) return;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      if (clockwise) {
        canvas.translate(image.height.toDouble(), 0);
        canvas.rotate(math.pi / 2);
      } else {
        canvas.translate(0, image.width.toDouble());
        canvas.rotate(-math.pi / 2);
      }
      canvas.drawImage(image, Offset.zero, Paint());
      final picture = recorder.endRecording();
      final rotated = await picture.toImage(image.height, image.width);
      picture.dispose();
      if (!mounted) {
        rotated.dispose();
        return;
      }
      _decoded.add(rotated);
      setState(() {
        _image = rotated;
        _zoom = 1.0;
        _transform.value = Matrix4.identity();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not rotate this photo.')));
      }
    }
  }

  Future<void> _flipHorizontal() async {
    final image = _image;
    if (image == null || _isCropping) return;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.translate(image.width.toDouble(), 0);
      canvas.scale(-1.0, 1.0);
      canvas.drawImage(image, Offset.zero, Paint());
      final picture = recorder.endRecording();
      final flipped = await picture.toImage(image.width, image.height);
      picture.dispose();
      if (!mounted) {
        flipped.dispose();
        return;
      }
      _decoded.add(flipped);
      setState(() {
        _image = flipped;
        _zoom = 1.0;
        _transform.value = Matrix4.identity();
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not flip this photo.')));
      }
    }
  }

  void _resetEdits() {
    if (_isCropping) return;
    setState(() {
      if (_originalImage != null) {
        _image = _originalImage;
      }
      _zoom = 1.0;
      _transform.value = Matrix4.identity();
    });
  }

  void _setZoom(double targetScale) {
    final side = _viewportSide;
    final current = _transform.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    if (currentScale <= 0) return;
    final double clamped = targetScale.clamp(1.0, 5.0);
    final double factor = clamped / currentScale;
    final Offset center = Offset(side / 2, side / 2);
    final Matrix4 updated = Matrix4.identity()
      ..translate(center.dx, center.dy)
      ..scale(factor)
      ..translate(-center.dx, -center.dy)
      ..multiply(current);

    // Clamp translation so the photo always covers the square viewport.
    final double maxOffset = side * (clamped - 1.0);
    final double tx = updated.storage[12].clamp(-maxOffset, 0.0);
    final double ty = updated.storage[13].clamp(-maxOffset, 0.0);
    updated.storage[12] = tx;
    updated.storage[13] = ty;

    setState(() {
      _zoom = clamped;
      _transform.value = updated;
    });
  }

  Future<void> _cropAndReturn() async {
    final image = _image;
    if (image == null || _isCropping) return;
    setState(() => _isCropping = true);
    try {
      final bytes = await _cropToSquare(image);
      if (!mounted) return;
      Navigator.pop(context, bytes);
      return;
    } catch (_) {
      // Cropping must never block the upload: fall back to the photo uncropped.
      final fallback = await _scaledOriginal(image);
      if (!mounted) return;
      if (fallback != null) {
        Navigator.pop(context, fallback);
        return;
      }
    } finally {
      if (mounted) setState(() => _isCropping = false);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not prepare the photo. Please pick it again.')),
      );
    }
  }

  Future<Uint8List> _cropToSquare(ui.Image image) async {
    final double side = _viewportSide;
    final double imageWidth = image.width.toDouble();
    final double imageHeight = image.height.toDouble();

    final double scale = math.max(side / imageWidth, side / imageHeight);
    final double offsetX = (side - imageWidth * scale) / 2;
    final double offsetY = (side - imageHeight * scale) / 2;

    final Offset topLeft = _transform.toScene(Offset.zero);
    final Offset bottomRight = _transform.toScene(Offset(side, side));

    final double left = ((topLeft.dx - offsetX) / scale).clamp(0.0, imageWidth);
    final double top = ((topLeft.dy - offsetY) / scale).clamp(0.0, imageHeight);
    final double right = ((bottomRight.dx - offsetX) / scale).clamp(0.0, imageWidth);
    final double bottom = ((bottomRight.dy - offsetY) / scale).clamp(0.0, imageHeight);
    if (right - left < 1 || bottom - top < 1) {
      throw StateError('empty crop rectangle');
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTRB(left, top, right, bottom),
      Rect.fromLTWH(0, 0, _outputSide, _outputSide),
      Paint()
        ..filterQuality = ui.FilterQuality.high
        ..isAntiAlias = true,
    );
    final picture = recorder.endRecording();
    final cropped = await picture.toImage(_outputSide.toInt(), _outputSide.toInt());
    picture.dispose();
    final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
    cropped.dispose();
    if (data == null) throw StateError('could not encode the cropped photo');
    return data.buffer.asUint8List();
  }

  Future<Uint8List?> _scaledOriginal(ui.Image image) async {
    try {
      const double maxSide = 1024;
      final double longest = math.max(image.width.toDouble(), image.height.toDouble());
      final double factor = longest > maxSide ? maxSide / longest : 1;
      final int width = math.max(1, (image.width * factor).round());
      final int height = math.max(1, (image.height * factor).round());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final scaled = await picture.toImage(width, height);
      picture.dispose();
      final data = await scaled.toByteData(format: ui.ImageByteFormat.png);
      scaled.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return widget.initialBytes;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Crop & Edit Photo', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (!_isCropping)
            TextButton.icon(
              onPressed: _pickAnotherPhoto,
              icon: const Icon(Icons.photo_library_outlined, color: Colors.white70, size: 18),
              label: const Text('Change', style: TextStyle(color: Colors.white70, fontSize: 13)),
            ),
          if (!_isCropping && _image != null)
            TextButton(
              onPressed: _cropAndReturn,
              child: const Text('UPLOAD', style: TextStyle(color: Color(0xFF4ADE80), fontWeight: FontWeight.bold, fontSize: 15)),
            ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: Center(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double side = math.max(180, math.min(constraints.maxWidth, constraints.maxHeight) - 32);
                      _viewportSide = side;
                      return SizedBox(width: side, height: side, child: _buildPreview(side));
                    },
                  ),
                ),
              ),
              _buildFooter(),
            ],
          ),
          if (_isCropping)
            Container(color: Colors.black54, child: const Center(child: CircularProgressIndicator(color: Colors.white))),
        ],
      ),
    );
  }

  Widget _buildPreview(double side) {
    if (_decodeError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
              const SizedBox(height: 12),
              const Text(
                'This photo could not be opened. Please pick a different one.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _pickAnotherPhoto,
                icon: const Icon(Icons.photo_library),
                label: const Text('Choose Another Photo'),
              ),
            ],
          ),
        ),
      );
    }
    final image = _image;
    if (image == null) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transform,
              minScale: 1,
              maxScale: 5,
              boundaryMargin: EdgeInsets.zero,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: side,
                height: side,
                child: RawImage(image: image, fit: BoxFit.cover, filterQuality: ui.FilterQuality.medium),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: CropOverlayPainter(circularGuide: _circularGuide)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditToolButton({required IconData icon, required String label, required VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      color: const Color(0xFF111827),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.zoom_out, color: Colors.white70, size: 18),
                Expanded(
                  child: Slider(
                    value: _zoom.clamp(1.0, 5.0),
                    min: 1.0,
                    max: 5.0,
                    activeColor: const Color(0xFF4A3AFF),
                    inactiveColor: Colors.white24,
                    onChanged: _isCropping || _image == null ? null : _setZoom,
                  ),
                ),
                const Icon(Icons.zoom_in, color: Colors.white70, size: 18),
                const SizedBox(width: 6),
                Text('${_zoom.toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildEditToolButton(icon: Icons.rotate_left, label: 'Rotate -90°', onTap: _isCropping ? null : () => _rotate(clockwise: false)),
                  _buildEditToolButton(icon: Icons.rotate_right, label: 'Rotate +90°', onTap: _isCropping ? null : () => _rotate(clockwise: true)),
                  _buildEditToolButton(icon: Icons.flip, label: 'Flip', onTap: _isCropping ? null : _flipHorizontal),
                  _buildEditToolButton(
                    icon: _circularGuide ? Icons.crop_square : Icons.circle_outlined,
                    label: _circularGuide ? 'Square Guide' : 'Circle Guide',
                    onTap: _isCropping ? null : () => setState(() => _circularGuide = !_circularGuide),
                  ),
                  _buildEditToolButton(icon: Icons.refresh, label: 'Reset', onTap: _isCropping ? null : _resetEdits),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: (_isCropping || _image == null) ? null : _cropAndReturn,
                icon: const Icon(Icons.check_circle_outline, color: Colors.white),
                label: const Text('Crop & Upload Profile Photo', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF093A7A),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pinch or use slider to zoom, drag to position before uploading.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[400], fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class CropOverlayPainter extends CustomPainter {
  final bool circularGuide;
  const CropOverlayPainter({this.circularGuide = true});

  @override
  void paint(Canvas canvas, Size size) {
    if (circularGuide) {
      final path = Path()
        ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
        ..addOval(Rect.fromLTWH(2, 2, size.width - 4, size.height - 4))
        ..fillType = PathFillType.evenOdd;
      canvas.drawPath(path, Paint()..color = Colors.black.withOpacity(0.45));
      canvas.drawOval(
        Rect.fromLTWH(2, 2, size.width - 4, size.height - 4),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    final frame = Paint()
      ..color = circularGuide ? Colors.white38 : Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = circularGuide ? 1 : 2;
    canvas.drawRect(Rect.fromLTWH(1, 1, size.width - 2, size.height - 2), frame);

    final guide = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final double x = size.width * i / 3;
      final double y = size.height * i / 3;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), guide);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }
  }

  @override
  bool shouldRepaint(covariant CropOverlayPainter oldDelegate) => oldDelegate.circularGuide != circularGuide;
}
