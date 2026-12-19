import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';
import 'dart:math';
import 'dart:async';
import 'package:my_flutter_app/presentation/customer_app/personal_loan_form_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/business_loan_form_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/general_loan_form_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/financial_checkup_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/emi_calculator_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/insurance_application_screen.dart';
import 'package:my_flutter_app/presentation/customer_app/my_loans_screen.dart';
import 'package:my_flutter_app/presentation/shared/help_support_screen.dart';
import 'package:my_flutter_app/presentation/b2b_network/banker_new_customers_screen.dart';

bool isBankerRole({Map<String, dynamic>? profile, String? cachedRole}) {
  final role = (profile?['role'] ??
          profile?['partnerType'] ??
          profile?['partner_type'] ??
          cachedRole ??
          '')
      .toString()
      .toLowerCase();
  return role.contains('bank');
}

class MyLoanDashboardScreen extends StatefulWidget {
  final String? userRole;
  const MyLoanDashboardScreen({super.key, this.userRole});
  @override
  State<MyLoanDashboardScreen> createState() => _MyLoanDashboardScreenState();
}

class _MyLoanDashboardScreenState extends State<MyLoanDashboardScreen> {
  String _userName = '';
  final _api = ApiService();
  final PageController _adController = PageController();
  int _currentAdIndex = 0;
  Timer? _adTimer;

  final List<Map<String, dynamic>> _loanCategories = [
    {'title': 'Personal Loan', 'icon': Icons.person, 'color': const Color(0xFF093A7A)},
    {'title': 'Business Loan', 'icon': Icons.business_center, 'color': const Color(0xFF27AE60)},
    {'title': 'Home Loan', 'icon': Icons.home, 'color': const Color(0xFF0984E3)},
    {'title': 'Mortgage Loan', 'icon': Icons.real_estate_agent, 'color': const Color(0xFFE17055)},
    {'title': 'Credit Card', 'icon': Icons.credit_card, 'color': const Color(0xFFFDCB6E)},
    {'title': 'Commercial Vehicle', 'icon': Icons.local_shipping, 'color': const Color(0xFF6C5CE7)},
    {'title': 'Car Loan', 'icon': Icons.directions_car, 'color': const Color(0xFF00CEC9)},
    {'title': 'Loan Transfer', 'icon': Icons.currency_exchange, 'color': const Color(0xFFD63031)},
  ];

  final List<Map<String, dynamic>> _insuranceCategories = [
    {'title': 'Health Insurance', 'icon': Icons.health_and_safety, 'color': const Color(0xFFE84393)},
    {'title': 'General Insurance', 'icon': Icons.shield, 'color': const Color(0xFF27AE60)},
    {'title': 'Vehicle Insurance', 'icon': Icons.directions_car, 'color': const Color(0xFF0984E3)},
    {'title': 'Loan Cover', 'icon': Icons.umbrella, 'color': const Color(0xFFE17055)},
  ];

  List<Map<String, dynamic>> _dynamicBanners = [];
  bool _isBannersLoading = true;
  Map<String, dynamic>? _activePromoVideo;
  List<Map<String, dynamic>> _recentLoans = [];
  bool _isLoansLoading = true;
  String? _loansError;
  bool _isBanker = false;
  int _freshFilesCount = 0;
  int _totalSharedFilesCount = 0;

  @override
  void initState() {
    super.initState();
    _isBanker = isBankerRole(cachedRole: widget.userRole ?? ApiClient.currentUserRole);
    _fetchUserName();
    _fetchBanners();
    _fetchPromoVideo();
    _fetchRecentLoans();
    if (_isBanker) {
      _fetchBankerSharedFilesCount();
    }
  }

  @override
  void didUpdateWidget(covariant MyLoanDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userRole != widget.userRole) {
      final banker = isBankerRole(cachedRole: widget.userRole ?? ApiClient.currentUserRole);
      if (banker != _isBanker) {
        setState(() => _isBanker = banker);
        if (banker) {
          _fetchBankerSharedFilesCount();
        }
      }
    }
  }
  @override
  void dispose() { _adTimer?.cancel(); _adController.dispose(); super.dispose(); }

  void _startAdTimer() {
    _adTimer?.cancel();
    if (_dynamicBanners.isEmpty) return;
    _adTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_adController.hasClients) {
        _currentAdIndex = (_currentAdIndex + 1) % _dynamicBanners.length;
        _adController.animateToPage(_currentAdIndex, duration: const Duration(milliseconds: 600), curve: Curves.easeInOut);
      }
    });
  }

  Future<void> _fetchBanners() async {
    try {
      final banners = await _api.fetchBanners();
      if (mounted) {
        setState(() {
          _dynamicBanners = banners.take(5).toList();
          _isBannersLoading = false;
        });
        _startAdTimer();
      }
    } catch (_) {
      // No banners is a valid state: the admin has not published an offer.
      // Showing invented rates or "instant approval" promises here would be a
      // claim no bank policy backs, so the carousel simply stays hidden.
      if (mounted) {
        setState(() {
          _dynamicBanners = [];
          _isBannersLoading = false;
        });
      }
    }
  }

  Future<void> _fetchPromoVideo() async {
    try {
      final video = await _api.fetchActivePromoVideo();
      if (!mounted) return;
      final rawUrl = video?['video_url']?.toString().trim() ?? '';
      setState(() {
        _activePromoVideo = rawUrl.isNotEmpty ? video : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _activePromoVideo = null);
      }
    }
  }

  Future<void> _fetchUserName() async {
    try {
      final p = await _api.fetchMyProfile();
      String name = (p['name'] ?? ApiClient.currentUserName ?? 'User').toString();
      if (name.contains(' ')) name = name.split(' ')[0];
      final banker = isBankerRole(profile: p, cachedRole: ApiClient.currentUserRole);
      if (mounted) {
        setState(() {
          _userName = name;
          _isBanker = banker;
        });
      }
      if (banker) {
        _fetchBankerSharedFilesCount();
      }
    } catch (_) {
      String name = (ApiClient.currentUserName ?? 'User').toString();
      if (name.contains(' ')) name = name.split(' ')[0];
      final banker = isBankerRole(cachedRole: ApiClient.currentUserRole);
      if (mounted) {
        setState(() {
          _userName = name;
          _isBanker = banker;
        });
      }
      if (banker) {
        _fetchBankerSharedFilesCount();
      }
    }
  }

  Future<void> _fetchBankerSharedFilesCount() async {
    try {
      final files = await _api.fetchBankerSharedFiles();
      final newCount = files
          .where((f) => (f['status'] ?? 'New').toString().toLowerCase() == 'new')
          .length;
      if (mounted) {
        setState(() {
          _totalSharedFilesCount = files.length;
          _freshFilesCount = newCount;
        });
      }
    } catch (_) {}
  }

  void _openFreshFilesPopup() {
    showFetchFreshFilesPopup(
      context,
      onUpdated: _fetchBankerSharedFilesCount,
    );
  }

  Future<void> _fetchRecentLoans() async {
    try {
      final loans = await _api.fetchMyLoans();
      if (!mounted) return;
      setState(() {
        _recentLoans = loans.take(3).toList();
        _loansError = null;
        _isLoansLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loansError = friendlyErrorMessage(e);
        _isLoansLoading = false;
      });
    }
  }

  void _openEmiCalculator() {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const EmiCalculatorScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final promoVideoUrl = ApiService.resolveMediaUrl(_activePromoVideo?['video_url']);
    final hasPromoVideo = promoVideoUrl != null && promoVideoUrl.isNotEmpty;

    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) {
        final hi = AppLocaleController.isHindi;
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _buildHeader(),
            if (hasPromoVideo) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: HomePromoVideoCard(
                  key: ValueKey(promoVideoUrl),
                  videoUrl: promoVideoUrl,
                  title: (_activePromoVideo?['title'] ?? '').toString(),
                  subtitle: (_activePromoVideo?['subtitle'] ?? '').toString(),
                ),
              ),
            ],
            const SizedBox(height: 20),
            _buildUtilityBanner(),
            const SizedBox(height: 24),
            _buildSectionTitle(hi ? 'लोन के लिए आवेदन करें' : 'Apply For Loan'),
            _buildLoanGrid(),
            const SizedBox(height: 24),
            _buildSectionTitle(hi ? 'बीमा के लिए आवेदन करें' : 'Apply For Insurance'),
            _buildInsuranceGrid(),
            const SizedBox(height: 24),
            _buildSectionTitle(hi ? 'हाल के आवेदन' : 'Recent Applications'),
            _buildApplicationsList(),
            const SizedBox(height: 40),
          ]),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.only(bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)), boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Hi, ', style: TextStyle(fontSize: 24, color: Colors.black87)),
          Text(_userName.isNotEmpty ? _userName : 'Guest', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF093A7A))),
          const Spacer(),
          GestureDetector(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => HelpSupportScreen(userName: _userName))), child: Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFF093A7A).withOpacity(0.1), shape: BoxShape.circle), child: const Icon(Icons.support_agent, color: Color(0xFF093A7A)))),
        ]),
        const SizedBox(height: 24),
        if (_isBannersLoading)
          SizedBox(height: 140, child: PageView.builder(itemCount: 1, itemBuilder: (context, index) => Container(margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(20)))))
        else if (_dynamicBanners.isNotEmpty) ...[
          SizedBox(height: 140, child: PageView.builder(controller: _adController, itemCount: _dynamicBanners.length, onPageChanged: (index) => setState(() => _currentAdIndex = index), itemBuilder: (context, index) {
            final ad = _dynamicBanners[index];
            final colorHex = (ad['color_hex'] != null && ad['color_hex'].toString().isNotEmpty) ? ad['color_hex'] : '0xFF093A7A';
            final color = Color(int.tryParse(colorHex) ?? 0xFF093A7A);
            final rawImg = ad['image_url'] ?? ad['imageUrl'];
            final String? imageUrl = (rawImg != null && rawImg.toString().isNotEmpty)
                ? (rawImg.toString().startsWith('http') ? rawImg.toString() : (ApiClient.baseUrl + (rawImg.toString().startsWith('/') ? rawImg.toString() : '/$rawImg')))
                : null;
            
            if (imageUrl != null && imageUrl.isNotEmpty) {
              return Container(margin: const EdgeInsets.symmetric(horizontal: 4), child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.network(imageUrl, fit: BoxFit.cover, width: double.infinity, height: double.infinity, errorBuilder: (context, error, stackTrace) => Container(color: color, padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text((ad['title'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 6), Text((ad['subtitle'] ?? '').toString(), style: const TextStyle(color: Colors.white70, fontSize: 13))])))));
            }
            return Container(margin: const EdgeInsets.symmetric(horizontal: 4), padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Text((ad['title'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 6), Text((ad['subtitle'] ?? '').toString(), style: const TextStyle(color: Colors.white70, fontSize: 13))]));
          })),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(_dynamicBanners.length, (index) => Container(margin: const EdgeInsets.symmetric(horizontal: 4), width: _currentAdIndex == index ? 24 : 8, height: 8, decoration: BoxDecoration(color: _currentAdIndex == index ? const Color(0xFF093A7A) : Colors.grey[300], borderRadius: BorderRadius.circular(4))))),
        ],
      ]),
    );
  }

  Widget _buildBankerFreshFilesCard() {
    final badgeText = _freshFilesCount > 0
        ? '$_freshFilesCount New'
        : (_totalSharedFilesCount > 0 ? '$_totalSharedFilesCount Files' : 'Open');
    final subtitleText = _freshFilesCount > 0
        ? '$_freshFilesCount fresh CRM file${_freshFilesCount == 1 ? '' : 's'} waiting for review & processing'
        : 'View & process customer loan files forwarded from Dhankund CRM';

    return GestureDetector(
      onTap: _openFreshFilesPopup,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F766E), Color(0xFF093A7A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF093A7A).withOpacity(0.22),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.folder_shared_rounded, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Fetch Fresh Files from Dhankund',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontSize: 14,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitleText,
                    style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _freshFilesCount > 0 ? const Color(0xFFF59E0B) : Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                badgeText,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 15),
          ],
        ),
      ),
    );
  }

  Widget _buildUtilityBanner() {
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Column(children: [
      if (_isBanker) ...[
        _buildBankerFreshFilesCard(),
        const SizedBox(height: 16),
      ],
      Row(children: [
        Expanded(child: GestureDetector(onTap: _openEmiCalculator, child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF093A7A).withOpacity(0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF093A7A).withOpacity(0.2))), child: const Row(children: [Icon(Icons.calculate, color: Color(0xFF093A7A)), SizedBox(width: 12), Expanded(child: Text('EMI Calculator', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF093A7A))))])))),
        const SizedBox(width: 16),
        Expanded(child: GestureDetector(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const MyLoansScreen())), child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF27AE60).withOpacity(0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF27AE60).withOpacity(0.2))), child: const Row(children: [Icon(Icons.assignment_outlined, color: Color(0xFF27AE60)), SizedBox(width: 12), Expanded(child: Text('My Loans', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF27AE60))))])))),
      ]),
      const SizedBox(height: 16),
      GestureDetector(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const FinancialCheckupScreen())), child: Container(width: double.infinity, padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: const Color(0xFF093A7A), borderRadius: BorderRadius.circular(12)), child: Row(children: [Container(padding: const EdgeInsets.all(10), decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle), child: const Icon(Icons.analytics_outlined, color: Colors.white, size: 24)), const SizedBox(width: 16), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('FREE CRIF SCORE & FINANCIAL CHECK-UP', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13, letterSpacing: 0.3)), SizedBox(height: 4), Text('Check free CRIF credit score (crifscore.com) & EMI capacity', style: TextStyle(color: Colors.white70, fontSize: 11))])), const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16)]))),
    ]));
  }

  Widget _buildSectionTitle(String title) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)));

  Widget _buildLoanGrid() {
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 16, mainAxisSpacing: 24, childAspectRatio: 0.6), itemCount: _loanCategories.length, itemBuilder: (context, index) {
      final category = _loanCategories[index];
      return GestureDetector(onTap: () {
        if (category['title'] == 'Personal Loan') { Navigator.push(context, MaterialPageRoute(builder: (context) => const PersonalLoanFormScreen())); }
        else if (category['title'] == 'Business Loan') { Navigator.push(context, MaterialPageRoute(builder: (context) => const BusinessLoanFormScreen())); }
        else { Navigator.push(context, MaterialPageRoute(builder: (context) => GeneralLoanFormScreen(loanTitle: category['title']))); }
      }, child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: (category['color'] as Color).withOpacity(0.1), shape: BoxShape.circle), child: Icon(category['icon'] as IconData, color: category['color'] as Color, size: 28)), const SizedBox(height: 8), Expanded(child: Text(category['title'] as String, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87)))]));
    });
  }

  Widget _buildInsuranceGrid() {
    return GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 16, mainAxisSpacing: 24, childAspectRatio: 0.6), itemCount: _insuranceCategories.length, itemBuilder: (context, index) {
      final category = _insuranceCategories[index];
      return GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => InsuranceApplicationScreen(insuranceType: category['title'] as String),
            ),
          );
        },
        child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: (category['color'] as Color).withOpacity(0.1), shape: BoxShape.circle), child: Icon(category['icon'] as IconData, color: category['color'] as Color, size: 28)),
          const SizedBox(height: 8),
          Expanded(child: Text(category['title'] as String, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.black87))),
        ]),
      );
    });
  }

  Color _loanStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
      case 'disbursed':
      case 'sanctioned':
        return const Color(0xFF27AE60);
      case 'rejected':
        return Colors.redAccent;
      case 'processing':
      case 'in review':
      case 'login done':
        return Colors.blue;
      default:
        return Colors.orange;
    }
  }

  Widget _buildApplicationsList() {
    if (_isLoansLoading) {
      return const Padding(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 24), child: Center(child: CircularProgressIndicator(color: Color(0xFF093A7A))));
    }
    if (_loansError != null && _recentLoans.isEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey[200]!)), child: Column(children: [Icon(Icons.cloud_off, size: 48, color: Colors.red[300]), const SizedBox(height: 12), Text(_loansError!, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[600], fontSize: 13)), const SizedBox(height: 12), TextButton(onPressed: _fetchRecentLoans, child: const Text('Retry'))])));
    }
    if (_recentLoans.isEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey[200]!)), child: Column(children: [Icon(Icons.description_outlined, size: 48, color: Colors.grey[400]), const SizedBox(height: 16), Text('No recent loan applications', style: TextStyle(color: Colors.grey[600], fontSize: 16)), const SizedBox(height: 8), Text('Apply for a loan above to track its status here.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey[400], fontSize: 13))])));
    }
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Column(children: [
      ..._recentLoans.map((loan) {
        final status = (loan['status'] ?? 'Pending').toString();
        final color = _loanStatusColor(status);
        final leadId = (loan['lead_id'] ?? loan['leadId'] ?? loan['id'] ?? '').toString();
        final amount = (loan['loan_amount'] ?? '').toString();
        return Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey[200]!)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text((loan['loan_type'] ?? 'Loan').toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20)), child: Text(status, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            if (amount.isNotEmpty) ...[
              Text('₹$amount', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF093A7A))),
              const SizedBox(width: 12),
            ],
            if (leadId.isNotEmpty) Expanded(child: Text('Lead: $leadId', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Colors.grey[600]))),
          ]),
        ]));
      }),
      TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const MyLoansScreen())), child: const Text('View All Applications')),
    ]));
  }
}

class EmiCalculatorBottomSheet extends StatefulWidget {
  const EmiCalculatorBottomSheet({super.key});
  @override
  State<EmiCalculatorBottomSheet> createState() => _EmiCalculatorBottomSheetState();
}

class _EmiCalculatorBottomSheetState extends State<EmiCalculatorBottomSheet> {
  double _principal = 100000;
  double _rate = 10.5;
  double _tenureYears = 5;

  double get _emi {
    double p = _principal;
    double r = _rate / (12 * 100);
    double n = _tenureYears * 12;
    if (r == 0) return p / n;
    return (p * r * pow(1 + r, n)) / (pow(1 + r, n) - 1);
  }

  @override
  Widget build(BuildContext context) {
    return Container(padding: const EdgeInsets.all(24), decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32))), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('EMI Calculator', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)), IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))]),
      const SizedBox(height: 24),
      _buildSliderRow('Loan Amount (₹)', _principal, 10000, 5000000, (val) => setState(() => _principal = val), '₹${_principal.toInt()}'),
      _buildSliderRow('Interest Rate (p.a)', _rate, 5.0, 20.0, (val) => setState(() => _rate = val), '${_rate.toStringAsFixed(1)}%'),
      _buildSliderRow('Tenure (Years)', _tenureYears, 1, 30, (val) => setState(() => _tenureYears = val), '${_tenureYears.toInt()} Yr'),
      const SizedBox(height: 32),
      Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: const Color(0xFF093A7A), borderRadius: BorderRadius.circular(12)), child: Column(children: [
        const Text('Your Monthly EMI', style: TextStyle(color: Colors.white70, fontSize: 14)),
        const SizedBox(height: 8),
        Text('₹${_emi.toInt()}', style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16), const Divider(color: Colors.white24), const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Principal', style: TextStyle(color: Colors.white70, fontSize: 12)), Text('₹${_principal.toInt()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [const Text('Total Interest', style: TextStyle(color: Colors.white70, fontSize: 12)), Text('₹${(_emi * _tenureYears * 12 - _principal).toInt()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
        ]),
      ])),
      const SizedBox(height: 16),
    ]));
  }

  Widget _buildSliderRow(String title, double value, double min, double max, ValueChanged<double> onChanged, String displayValue) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(title, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)), Text(displayValue, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF093A7A)))]),
      Slider(value: value, min: min, max: max, activeColor: const Color(0xFF093A7A), inactiveColor: const Color(0xFF093A7A).withOpacity(0.1), onChanged: onChanged),
    ]);
  }
}

/// Auto-playing promotional video card rendered directly below the App Banner
/// on the My Loan dashboard ONLY when an active video is configured in CRM.
class HomePromoVideoCard extends StatefulWidget {
  final String videoUrl;
  final String title;
  final String subtitle;

  const HomePromoVideoCard({
    super.key,
    required this.videoUrl,
    this.title = '',
    this.subtitle = '',
  });

  @override
  State<HomePromoVideoCard> createState() => _HomePromoVideoCardState();
}

class _HomePromoVideoCardState extends State<HomePromoVideoCard> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _failed = false;
  bool _isMuted = true;
  bool _isPlaying = true;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    try {
      final uri = Uri.tryParse(widget.videoUrl);
      if (uri == null) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      final ctrl = VideoPlayerController.networkUrl(uri);
      _controller = ctrl;
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(0.0);
      await ctrl.play();
      if (!mounted) {
        ctrl.dispose();
        return;
      }
      setState(() {
        _initialized = true;
        _isPlaying = true;
        _isMuted = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    final c = _controller;
    if (c == null || !_initialized) return;
    final nextMuted = !_isMuted;
    c.setVolume(nextMuted ? 0.0 : 1.0);
    setState(() => _isMuted = nextMuted);
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null || !_initialized) return;
    if (_isPlaying) {
      c.pause();
      setState(() => _isPlaying = false);
    } else {
      c.play();
      setState(() => _isPlaying = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();

    final aspect = (_initialized && _controller != null && _controller!.value.aspectRatio > 0)
        ? _controller!.value.aspectRatio.clamp(1.25, 2.2)
        : 16 / 9;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: aspect,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_initialized && _controller != null)
                  GestureDetector(
                    onTap: _togglePlayPause,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      clipBehavior: Clip.hardEdge,
                      child: SizedBox(
                        width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 16,
                        height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 9,
                        child: VideoPlayer(_controller!),
                      ),
                    ),
                  )
                else
                  Container(
                    color: const Color(0xFF0F172A),
                    alignment: Alignment.center,
                    child: const CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                  ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _overlayControl(
                        icon: _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        onTap: _togglePlayPause,
                      ),
                      const SizedBox(width: 8),
                      _overlayControl(
                        icon: _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        onTap: _toggleMute,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.title.trim().isNotEmpty || widget.subtitle.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.title.trim().isNotEmpty)
                    Text(
                      widget.title.trim(),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF093A7A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (widget.subtitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle.trim(),
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _overlayControl({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.55),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }
}
