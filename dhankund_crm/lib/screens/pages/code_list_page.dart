import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../api_service.dart';
import '../../bank_policy_helpers.dart';
import '../../theme/app_theme.dart';
import '../../utils/responsive_utils.dart';
import '../../widgets/glass_card.dart';

class CodeListPage extends StatefulWidget {
  const CodeListPage({super.key});

  @override
  State<CodeListPage> createState() => _CodeListPageState();
}

class _CodeListPageState extends State<CodeListPage> {
  final ApiService _api = ApiService();
  final TextEditingController _searchCtrl = TextEditingController();

  bool _isLoading = true;
  String? _loadError;
  List<Map<String, dynamic>> _codes = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadCodes();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCodes() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final list = await _api.fetchAdminBankCodes();
      if (!mounted) return;
      setState(() {
        _codes = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString();
      });
    }
  }

  List<Map<String, dynamic>> get _filteredCodes {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _codes;
    return _codes.where((item) {
      final bank = (item['bank_name'] ?? '').toString().toLowerCase();
      final code = (item['code'] ?? '').toString().toLowerCase();
      final prod = (item['product_type'] ?? '').toString().toLowerCase();
      final city = (item['branch_city'] ?? '').toString().toLowerCase();
      final rm = (item['rm_name'] ?? '').toString().toLowerCase();
      return bank.contains(q) || code.contains(q) || prod.contains(q) || city.contains(q) || rm.contains(q);
    }).toList();
  }

  Future<void> _showCodeFormDialog({Map<String, dynamic>? existing}) async {
    final isEdit = existing != null;
    final bankCtrl = TextEditingController(text: (existing?['bank_name'] ?? '').toString());
    final codeCtrl = TextEditingController(text: (existing?['code'] ?? '').toString());
    final productCtrl = TextEditingController(text: (existing?['product_type'] ?? '').toString());
    final cityCtrl = TextEditingController(text: (existing?['branch_city'] ?? '').toString());
    final rmNameCtrl = TextEditingController(text: (existing?['rm_name'] ?? '').toString());
    final rmMobileCtrl = TextEditingController(text: (existing?['rm_mobile'] ?? '').toString());
    final remarksCtrl = TextEditingController(text: (existing?['remarks'] ?? '').toString());
    final orderCtrl = TextEditingController(text: (existing?['display_order'] ?? 0).toString());
    bool isActive = existing == null ? true : (existing['is_active'] == true || existing['is_active'] == 1);
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.obsidianMedium,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Icon(isEdit ? Icons.edit_outlined : Icons.add_business_outlined, color: AppTheme.royalGold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isEdit ? 'Edit Bank / NBFC Code' : 'Add New Bank / NBFC Code',
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: AppTheme.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: ResponsiveUtils.dialogWidth(ctx, 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'All active codes saved here are instantly synced to the Mobile App under My Profile → Code List.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: bankCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Bank / NBFC Name *',
                      hintText: 'e.g. HDFC Bank, ICICI Bank, Bajaj Finserv',
                      prefixIcon: Icon(Icons.account_balance_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dhankund DSA / Channel Code *',
                      hintText: 'e.g. DHN-HDFC-45821',
                      prefixIcon: Icon(Icons.qr_code_2_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: productCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Product / Loan Type',
                            hintText: 'PL / BL / HL / LAP / All',
                            prefixIcon: Icon(Icons.category_outlined, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Branch / City',
                            hintText: 'e.g. Indore / Pan MP',
                            prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: rmNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'RM / Coordinator Name',
                            prefixIcon: Icon(Icons.person_outline, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: rmMobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'RM Mobile',
                            prefixIcon: Icon(Icons.phone_outlined, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: remarksCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Remarks / Notes',
                            hintText: 'Optional code instructions',
                            prefixIcon: Icon(Icons.notes_outlined, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: orderCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Order',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Visible on Mobile App (Active)',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      ),
                      value: isActive,
                      activeColor: AppTheme.emeraldGreen,
                      onChanged: saving ? null : (v) => setDialogState(() => isActive = v),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final bankName = bankCtrl.text.trim();
                      final code = codeCtrl.text.trim();
                      if (bankName.isEmpty || code.isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Bank / NBFC Name and Code are required.'),
                            backgroundColor: AppTheme.rubyRed,
                          ),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      final payload = {
                        'bank_name': bankName,
                        'code': code,
                        'product_type': productCtrl.text.trim(),
                        'branch_city': cityCtrl.text.trim(),
                        'rm_name': rmNameCtrl.text.trim(),
                        'rm_mobile': rmMobileCtrl.text.trim(),
                        'remarks': remarksCtrl.text.trim(),
                        'display_order': int.tryParse(orderCtrl.text.trim()) ?? 0,
                        'is_active': isActive,
                      };
                      try {
                        if (isEdit) {
                          await _api.updateBankCode(existing['id'].toString(), payload);
                        } else {
                          await _api.createBankCode(payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _loadCodes();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(isEdit ? 'Code updated successfully!' : 'Code added & synced to Mobile App!'),
                              backgroundColor: AppTheme.emeraldGreen,
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save failed: $e'), backgroundColor: AppTheme.rubyRed),
                          );
                        }
                      }
                    },
              icon: saving
                  ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.save_outlined, size: 16),
              label: Text(isEdit ? 'Update Code' : 'Save Code'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );

    bankCtrl.dispose();
    codeCtrl.dispose();
    productCtrl.dispose();
    cityCtrl.dispose();
    rmNameCtrl.dispose();
    rmMobileCtrl.dispose();
    remarksCtrl.dispose();
    orderCtrl.dispose();
  }

  Future<void> _toggleActive(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    final nextActive = !(item['is_active'] == true || item['is_active'] == 1);
    try {
      await _api.updateBankCode(id, {
        'bank_name': item['bank_name'],
        'code': item['code'],
        'product_type': item['product_type'] ?? '',
        'branch_city': item['branch_city'] ?? '',
        'rm_name': item['rm_name'] ?? '',
        'rm_mobile': item['rm_mobile'] ?? '',
        'remarks': item['remarks'] ?? '',
        'display_order': item['display_order'] ?? 0,
        'is_active': nextActive,
      });
      await _loadCodes();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status update failed: $e'), backgroundColor: AppTheme.rubyRed),
        );
      }
    }
  }

  Future<void> _deleteCode(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    final bank = (item['bank_name'] ?? 'Code').toString();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.obsidianMedium,
        title: const Text('Delete Bank / NBFC Code', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('Remove "$bank" (${item['code'] ?? ''}) from CRM and Mobile App?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.rubyRed, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _api.deleteBankCode(id);
      await _loadCodes();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Code deleted.'), backgroundColor: AppTheme.emeraldGreen),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e'), backgroundColor: AppTheme.rubyRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveUtils.isMobile(context);
    final filtered = _filteredCodes;
    final activeCount = _codes.where((c) => c['is_active'] == true || c['is_active'] == 1).length;

    return Padding(
      padding: EdgeInsets.all(isMobile ? 14.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bank & NBFC Code List',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                          fontSize: isMobile ? 20 : null,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage Dhankund channel codes across Banks & NBFCs ($activeCount active / ${_codes.length} total). Synced live to Mobile App → My Profile → Code List.',
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _loadCodes,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Refresh'),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _showCodeFormDialog(),
                    icon: const Icon(Icons.add, color: Colors.white, size: 18),
                    label: const Text('Add Bank / NBFC Code', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.royalGold,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search by Bank/NBFC name, Code, Product, City, or RM...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 16),

          if (_loadError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PolicyPalette.negativeBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PolicyPalette.negativeBorder),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: PolicyPalette.negativeFg, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Error loading code list: $_loadError', style: const TextStyle(color: PolicyPalette.negativeFg, fontSize: 12)),
                    ),
                    TextButton(onPressed: _loadCodes, child: const Text('Retry')),
                  ],
                ),
              ),
            ),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.royalGold))
                : filtered.isEmpty
                    ? Center(
                        child: GlassCard(
                          padding: 28,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.qr_code_2_outlined, size: 48, color: AppTheme.textSecondary),
                              const SizedBox(height: 12),
                              Text(
                                _codes.isEmpty ? 'No Bank / NBFC Codes Added Yet' : 'No Matching Codes Found',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Feed your Dhankund Bank & NBFC channel codes here so partners can view them in the mobile app.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: () => _showCodeFormDialog(),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Add First Code'),
                                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.royalGold, foregroundColor: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: isMobile ? 600 : 420,
                          mainAxisExtent: 215,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final bank = (item['bank_name'] ?? '').toString();
                          final code = (item['code'] ?? '').toString();
                          final product = (item['product_type'] ?? '').toString();
                          final city = (item['branch_city'] ?? '').toString();
                          final rmName = (item['rm_name'] ?? '').toString();
                          final rmMobile = (item['rm_mobile'] ?? '').toString();
                          final remarks = (item['remarks'] ?? '').toString();
                          final isActive = item['is_active'] == true || item['is_active'] == 1;

                          return GlassCard(
                            padding: 16,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppTheme.royalGold.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.account_balance, color: AppTheme.royalGold, size: 20),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            bank,
                                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if (product.isNotEmpty || city.isNotEmpty)
                                            Text(
                                              [if (product.isNotEmpty) product, if (city.isNotEmpty) city].join(' • '),
                                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isActive ? PolicyPalette.positiveBg : PolicyPalette.neutralBg,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: isActive ? PolicyPalette.positiveBorder : PolicyPalette.neutralBorder),
                                      ),
                                      child: Text(
                                        isActive ? 'Active' : 'Hidden',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: isActive ? PolicyPalette.positiveFg : AppTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: AppTheme.obsidianLight,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppTheme.royalGold.withOpacity(0.25)),
                                  ),
                                  child: Row(
                                    children: [
                                      const Text('CODE: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.textSecondary)),
                                      Expanded(
                                        child: SelectableText(
                                          code,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.royalGold,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () {
                                          Clipboard.setData(ClipboardData(text: code));
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(content: Text('Copied $bank code: $code'), duration: const Duration(seconds: 2)),
                                          );
                                        },
                                        child: const Icon(Icons.copy_rounded, size: 16, color: AppTheme.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (rmName.isNotEmpty || rmMobile.isNotEmpty)
                                  Text(
                                    'RM: ${[if (rmName.isNotEmpty) rmName, if (rmMobile.isNotEmpty) rmMobile].join(' • ')}',
                                    style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                if (remarks.isNotEmpty)
                                  Text(
                                    remarks,
                                    style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                const Spacer(),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      tooltip: isActive ? 'Hide from App' : 'Show on App',
                                      icon: Icon(isActive ? Icons.visibility : Icons.visibility_off, size: 19, color: isActive ? AppTheme.royalGold : Colors.grey),
                                      onPressed: () => _toggleActive(item),
                                    ),
                                    IconButton(
                                      tooltip: 'Edit Code',
                                      icon: const Icon(Icons.edit_outlined, size: 19, color: AppTheme.royalGold),
                                      onPressed: () => _showCodeFormDialog(existing: item),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete Code',
                                      icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.rubyRed),
                                      onPressed: () => _deleteCode(item),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
