import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide language controller supporting English (`en`) and Hindi (`hi`).
class AppLocaleController {
  static const String _prefKey = 'dhankund_app_language';
  static final ValueNotifier<String> current = ValueNotifier<String>('en');

  static bool get isHindi => current.value == 'hi';
  static String get code => current.value;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = (prefs.getString(_prefKey) ?? 'en').trim().toLowerCase();
      current.value = saved == 'hi' ? 'hi' : 'en';
    } catch (_) {
      current.value = 'en';
    }
  }

  static Future<void> setLanguage(String langCode) async {
    final normalized = langCode.trim().toLowerCase() == 'hi' ? 'hi' : 'en';
    current.value = normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  /// Picks between English and Hindi text based on the active language.
  static String pick(String en, String hi) => isHindi ? hi : en;

  static String tr(String key) {
    final lang = isHindi ? 'hi' : 'en';
    return _strings[key]?[lang] ?? _strings[key]?['en'] ?? key;
  }

  static const Map<String, Map<String, String>> _strings = {
    'app_name': {'en': 'Dhankund', 'hi': 'धनकुंड'},
    'my_loan': {'en': 'My Loan', 'hi': 'मेरा लोन'},
    'my_referral': {'en': 'My Referral', 'hi': 'मेरा रेफरल'},
    'my_referrals': {'en': 'My Referrals', 'hi': 'मेरे रेफरल'},
    'news_feed': {'en': 'News Feed', 'hi': 'न्यूज़ फ़ीड'},
    'my_earnings': {'en': 'My Earnings', 'hi': 'मेरी कमाई'},
    'my_profile': {'en': 'My Profile', 'hi': 'मेरी प्रोफ़ाइल'},
    'social_wall': {'en': 'Social Wall', 'hi': 'सोशल वॉल'},
    'announcements': {'en': 'Announcements', 'hi': 'घोषणाएँ'},
    'refer_a_lead': {'en': 'Refer a Lead', 'hi': 'लीड रेफर करें'},
    'add_announcement': {'en': 'Add Announcement', 'hi': 'घोषणा जोड़ें'},
    'my_status': {'en': 'My Status', 'hi': 'मेरा स्टेटस'},
    'edit_profile': {'en': 'Edit Profile', 'hi': 'प्रोफ़ाइल संपादित करें'},
    'full_details': {'en': 'FULL DETAILS', 'hi': 'पूर्ण विवरण'},
    'personal_security': {'en': 'PERSONAL DETAILS & SECURITY', 'hi': 'व्यक्तिगत विवरण एवं सुरक्षा'},
    'other_preferences': {'en': 'OTHER PREFERENCES & SUPPORT', 'hi': 'अन्य विकल्प एवं सहायता'},
    'account_status': {'en': 'ACCOUNT STATUS', 'hi': 'खाता स्थिति'},
    'partner_id': {'en': 'Partner ID', 'hi': 'पार्टनर आईडी'},
    'customer_id': {'en': 'Customer ID', 'hi': 'ग्राहक आईडी'},
    'partner_since': {'en': 'Partner Since', 'hi': 'पार्टनर जुड़ने की तिथि'},
    'customer_since': {'en': 'Customer Since', 'hi': 'ग्राहक जुड़ने की तिथि'},
    'language': {'en': 'App Language', 'hi': 'ऐप भाषा (Language)'},
    'code_list': {'en': 'Code List', 'hi': 'कोड लिस्ट (बैंक / NBFC)'},
    'code_list_sub': {
      'en': 'Dhankund Bank & NBFC open channel codes',
      'hi': 'धनकुंड के सभी बैंक एवं NBFC कोड की सूची'
    },
    'about_us': {'en': 'About Us', 'hi': 'हमारे बारे में (About Us)'},
    'about_us_sub': {
      'en': 'Dhankund Loan Services & Dhankund Global Pvt. Ltd.',
      'hi': 'धनकुंड लोन सर्विसेज़ एवं धनकुंड ग्लोबल प्रा. लि.'
    },
    'faqs': {'en': 'FAQs', 'hi': 'सामान्य प्रश्न (FAQs)'},
    'help_support': {'en': 'Help & Support', 'hi': 'सहायता एवं संपर्क'},
    'invite_friends': {'en': 'Invite Friends', 'hi': 'मित्रों को आमंत्रित करें'},
    'logout_session': {'en': 'Logout Session', 'hi': 'लॉग आउट करें'},
    'ai_assistant': {'en': 'Dhankund Loan AI', 'hi': 'धनकुंड लोन एआई'},
    'required_documents': {'en': 'Required Documents', 'hi': 'आवश्यक दस्तावेज़'},
    'view_required_docs': {
      'en': 'View Required Documents List',
      'hi': 'इस लोन के आवश्यक दस्तावेज़ देखें'
    },
    'apply_for_loan': {'en': 'Apply for a Loan', 'hi': 'लोन के लिए आवेदन करें'},
    'explore_services': {
      'en': 'Explore Dhankund Financial Services',
      'hi': 'धनकुंड वित्तीय सेवाएँ देखें'
    },
    'notifications': {'en': 'Notifications & Reminders', 'hi': 'सूचनाएँ एवं रिमाइंडर'},
  };
}
