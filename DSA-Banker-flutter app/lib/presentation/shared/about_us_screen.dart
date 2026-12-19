import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';

class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});

  Future<void> _launchUri(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) {
        final hi = AppLocaleController.isHindi;
        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            title: Text(hi ? 'हमारे बारे में (About Us)' : 'About Us'),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF093A7A),
            elevation: 0,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand Hero Banner
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF093A7A), Color(0xFF1D4ED8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF093A7A).withOpacity(0.22),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.account_balance, color: Colors.white, size: 30),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'DHANKUND',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hi
                            ? 'धनकुंड लोन सर्विसेज़ एवं धनकुंड ग्लोबल प्राइवेट लिमिटेड'
                            : 'Dhankund Loan Services & Dhankund Global Private Limited',
                        style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        hi
                            ? 'इंदौर एवं पूरे भारत में ग्राहकों, डीएसए, कनेक्टर्स और बैंकर्स को जोड़ने वाला एक विश्वसनीय वित्तीय एवं लोन सलाहकार मंच।'
                            : 'A trusted financial & loan advisory ecosystem from Indore connecting customers, DSAs, connectors, and leading banks/NBFCs across India.',
                        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.45),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Section 1: Dhankund Loan Services
                _buildInfoCard(
                  icon: Icons.monetization_on_outlined,
                  iconColor: const Color(0xFF093A7A),
                  title: hi ? 'धनकुंड लोन सर्विसेज़ (Dhankund Loan Services)' : 'Dhankund Loan Services',
                  body: hi
                      ? 'धनकुंड लोन सर्विसेज़ ग्राहकों और व्यापारियों को सरल, पारदर्शी और तेज़ ऋण समाधान प्रदान करने के लिए समर्पित है। हम प्रमुख राष्ट्रीयकृत बैंकों, प्राइवेट बैंकों और NBFCs के साथ साझेदारी में सर्वश्रेष्ठ ब्याज दरों और न्यूनतम कागजी प्रक्रिया के साथ ऋण उपलब्ध कराते हैं।'
                      : 'Dhankund Loan Services is dedicated to delivering fast, transparent, and customer-first loan solutions for individuals, professionals, and businesses. Partnered with leading Nationalized Banks, Private Banks, and NBFCs, we match every borrower with the best interest rate, maximum eligibility, and quick disbursement.',
                  highlights: hi
                      ? const [
                          'पर्सनल लोन एवं सैलरीड इंस्टेंट लोन',
                          'बिज़नेस लोन, MSME / उद्यम एवं CC/OD वर्किंग कैपिटल',
                          'होम लोन, बैलेंस ट्रांसफर एवं टॉप-अप सुविधा',
                          'मॉर्गेज लोन (LAP — रिहायशी, कमर्शियल एवं प्रॉपर्टी)',
                          'कार लोन, कमर्शियल व्हीकल (CV) लोन व क्रेडिट कार्ड',
                        ]
                      : const [
                          'Personal Loans & Instant Salaried Loans',
                          'Business Loans, MSME / Udyam & CC/OD Working Capital',
                          'Home Loans, Balance Transfer & Top-Up Facilities',
                          'Mortgage Loans (Loan Against Property — Residential & Commercial)',
                          'Car Loans, Commercial Vehicle (CV) Loans & Credit Cards',
                        ],
                ),
                const SizedBox(height: 16),

                // Section 2: Dhankund Global Private Limited
                _buildInfoCard(
                  icon: Icons.corporate_fare_outlined,
                  iconColor: const Color(0xFF16A34A),
                  title: hi
                      ? 'धनकुंड ग्लोबल प्राइवेट लिमिटेड (Dhankund Global Pvt. Ltd.)'
                      : 'Dhankund Global Private Limited',
                  body: hi
                      ? 'धनकुंड ग्लोबल प्राइवेट लिमिटेड एक पंजीकृत कॉर्पोरेट वित्तीय सेवा एवं तकनीकी मंच कंपनी है जो डिजिटल लोन डिस्ट्रीब्यूशन, B2B DSA/कनेक्टर नेटवर्क, बैंकर पॉलिसी एकीकरण और पारदर्शी कमीशन/पेआउट प्रबंधन प्रदान करती है। हमारा उद्देश्य आधुनिक क्लाउड तकनीक और विशेषज्ञ सलाहकारों के माध्यम से भारत के हर शहर तक भरोसेमंद वित्तीय सेवाएँ पहुँचाना है।'
                      : 'Dhankund Global Private Limited is an incorporated financial services & fintech consulting company building a unified digital loan distribution platform. Through our B2B DSA, Connector, and Banker ecosystem, real-time CRM tracking, verified bank policies, and transparent payout settlement, we empower partners and borrowers with institutional-grade financial consulting.',
                  highlights: hi
                      ? const [
                          'एकीकृत B2B DSA, कनेक्टर एवं बैंकर नेटवर्क प्लेटफॉर्म',
                          'रीयल-टाइम लीड ट्रैकिंग एवं पारदर्शी बैंक पेआउट सिस्टम',
                          'देश के 50+ प्रमुख बैंकों व NBFCs के साथ डायरेक्ट कोड नेटवर्क',
                          'उच्च सुरक्षा मानक एवं समर्पित इंदौर कॉर्पोरेट सहायता टीम',
                        ]
                      : const [
                          'Unified B2B DSA, Connector & Banker Distribution Platform',
                          'Real-time Loan Pipeline Tracking & Transparent Payout System',
                          'Direct Channel Codes across 50+ Partner Banks & NBFCs',
                          'Secure Digital Documentation & Dedicated Corporate Support Desk',
                        ],
                ),
                const SizedBox(height: 16),

                // Contact Card
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hi ? 'संपर्क विवरण' : 'Corporate Contact',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF093A7A),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _contactRow(
                        Icons.location_on_outlined,
                        hi ? 'मुख्यालय' : 'Head Office',
                        hi ? 'इंदौर, मध्य प्रदेश, भारत' : 'Indore, Madhya Pradesh, India',
                        null,
                      ),
                      const Divider(height: 16),
                      _contactRow(
                        Icons.phone_outlined,
                        hi ? 'हेल्पलाइन नंबर' : 'Helpline',
                        '+91 96690 84666',
                        () => _launchUri('tel:+919669084666'),
                      ),
                      const Divider(height: 16),
                      _contactRow(
                        Icons.email_outlined,
                        hi ? 'आधिकारिक ईमेल' : 'Official Email',
                        'info@dhankund.com',
                        () => _launchUri('mailto:info@dhankund.com'),
                      ),
                      const Divider(height: 16),
                      _contactRow(
                        Icons.language_outlined,
                        hi ? 'आधिकारिक वेबसाइट' : 'Official Website',
                        'https://dhankund.com',
                        () => _launchUri('https://dhankund.com'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String body,
    required List<String> highlights,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.025), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Color(0xFF1A1D1F)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569), height: 1.5),
          ),
          const SizedBox(height: 12),
          ...highlights.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle, size: 16, color: iconColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1E293B)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contactRow(IconData icon, String label, String value, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF093A7A), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
                Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1A1D1F))),
              ],
            ),
          ),
          if (onTap != null) const Icon(Icons.open_in_new, size: 16, color: Color(0xFF093A7A)),
        ],
      ),
    );
  }
}
