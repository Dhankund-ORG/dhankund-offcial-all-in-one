import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';

class CodeListScreen extends StatefulWidget {
  final List<Map<String, dynamic>>? initialCodes;
  const CodeListScreen({super.key, this.initialCodes});

  @override
  State<CodeListScreen> createState() => _CodeListScreenState();
}

class _CodeListScreenState extends State<CodeListScreen> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _codes = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialCodes != null) {
      _codes = widget.initialCodes!;
      _isLoading = false;
    } else {
      _loadCodes();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCodes() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await _api.fetchBankCodes();
      if (!mounted) return;
      setState(() {
        _codes = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyErrorMessage(e);
      });
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _codes;
    return _codes.where((item) {
      final bank = (item['bank_name'] ?? '').toString().toLowerCase();
      final code = (item['code'] ?? '').toString().toLowerCase();
      final prod = (item['product_type'] ?? '').toString().toLowerCase();
      final city = (item['branch_city'] ?? '').toString().toLowerCase();
      return bank.contains(q) || code.contains(q) || prod.contains(q) || city.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) {
        final hi = AppLocaleController.isHindi;
        final items = _filtered;

        return Scaffold(
          backgroundColor: const Color(0xFFF5F7FA),
          appBar: AppBar(
            title: Text(hi ? 'कोड लिस्ट (बैंक / NBFC)' : 'Code List'),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF093A7A),
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _loadCodes,
              ),
            ],
          ),
          body: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hi
                          ? 'धनकुंड के विभिन्न बैंकों और NBFCs में सक्रिय चैनल कोड की लाइव सूची'
                          : 'Live list of Dhankund open channel codes across Banks & NBFCs',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText: hi ? 'बैंक, NBFC, कोड या प्रोडक्ट खोजें...' : 'Search Bank, NBFC, Code or Product...',
                        prefixIcon: const Icon(Icons.search, color: Color(0xFF093A7A), size: 20),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFF093A7A)))
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.cloud_off, size: 48, color: Colors.redAccent),
                                  const SizedBox(height: 10),
                                  Text(_error!, textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  ElevatedButton(onPressed: _loadCodes, child: Text(hi ? 'पुनः प्रयास करें' : 'Retry')),
                                ],
                              ),
                            ),
                          )
                        : items.isEmpty
                            ? RefreshIndicator(
                                onRefresh: _loadCodes,
                                child: ListView(
                                  children: [
                                    const SizedBox(height: 110),
                                    Center(
                                      child: Column(
                                        children: [
                                          Icon(Icons.qr_code_2_outlined, size: 56, color: Colors.grey[400]),
                                          const SizedBox(height: 12),
                                          Text(
                                            hi ? 'अभी कोई बैंक / NBFC कोड उपलब्ध नहीं है' : 'No Bank / NBFC codes available yet',
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            hi
                                                ? 'सीआरएम में जोड़े जाने वाले सभी कोड यहाँ अपने-आप दिखाई देंगे।'
                                                : 'Codes added in CRM will automatically appear here.',
                                            style: const TextStyle(fontSize: 12.5, color: Colors.grey),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _loadCodes,
                                color: const Color(0xFF093A7A),
                                child: ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: items.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                                  itemBuilder: (context, index) {
                                    final item = items[index];
                                    final bank = (item['bank_name'] ?? '').toString();
                                    final code = (item['code'] ?? '').toString();
                                    final product = (item['product_type'] ?? '').toString();
                                    final city = (item['branch_city'] ?? '').toString();
                                    final rmName = (item['rm_name'] ?? '').toString();
                                    final rmMobile = (item['rm_mobile'] ?? '').toString();
                                    final remarks = (item['remarks'] ?? '').toString();

                                    return Container(
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                        boxShadow: [
                                          BoxShadow(color: Colors.black.withOpacity(0.025), blurRadius: 8, offset: const Offset(0, 2)),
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
                                                  color: const Color(0xFF093A7A).withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: const Icon(Icons.account_balance, color: Color(0xFF093A7A), size: 20),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      bank,
                                                      style: const TextStyle(
                                                        fontSize: 15.5,
                                                        fontWeight: FontWeight.bold,
                                                        color: Color(0xFF1A1D1F),
                                                      ),
                                                    ),
                                                    if (product.isNotEmpty || city.isNotEmpty)
                                                      Text(
                                                        [if (product.isNotEmpty) product, if (city.isNotEmpty) city].join(' • '),
                                                        style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF8FAFC),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFF093A7A).withOpacity(0.22)),
                                            ),
                                            child: Row(
                                              children: [
                                                Text(
                                                  hi ? 'कोड: ' : 'CODE: ',
                                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.grey),
                                                ),
                                                Expanded(
                                                  child: SelectableText(
                                                    code,
                                                    style: const TextStyle(
                                                      fontSize: 15,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFF093A7A),
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ),
                                                InkWell(
                                                  onTap: () {
                                                    Clipboard.setData(ClipboardData(text: code));
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(
                                                        content: Text(hi ? '$bank का कोड कॉपी हो गया: $code' : 'Copied $bank code: $code'),
                                                        duration: const Duration(seconds: 2),
                                                        backgroundColor: const Color(0xFF093A7A),
                                                      ),
                                                    );
                                                  },
                                                  borderRadius: BorderRadius.circular(8),
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                                    decoration: BoxDecoration(
                                                      color: const Color(0xFF093A7A),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Icon(Icons.copy, size: 13, color: Colors.white),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          hi ? 'कॉपी' : 'Copy',
                                                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (rmName.isNotEmpty || rmMobile.isNotEmpty) ...[
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                const Icon(Icons.support_agent, size: 15, color: Color(0xFF64748B)),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    'RM: ${[if (rmName.isNotEmpty) rmName, if (rmMobile.isNotEmpty) rmMobile].join(' • ')}',
                                                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                                                  ),
                                                ),
                                                if (rmMobile.isNotEmpty)
                                                  InkWell(
                                                    onTap: () async {
                                                      final uri = Uri.parse('tel:$rmMobile');
                                                      if (await canLaunchUrl(uri)) launchUrl(uri);
                                                    },
                                                    child: const Padding(
                                                      padding: EdgeInsets.all(4),
                                                      child: Icon(Icons.call, size: 18, color: Color(0xFF16A34A)),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                          if (remarks.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              remarks,
                                              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
              ),
            ],
          ),
        );
      },
    );
  }
}
