import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:my_flutter_app/services/api_service.dart';

typedef BankerFilesFetcher = Future<List<Map<String, dynamic>>> Function();
typedef BankerFileStatusUpdater = Future<void> Function(String id, String status, {String? remarks});

Future<void> showFetchFreshFilesPopup(
  BuildContext context, {
  VoidCallback? onUpdated,
  BankerFilesFetcher? fetchFilesOverride,
  BankerFileStatusUpdater? updateStatusOverride,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => BankerFreshFilesPopup(
      onUpdated: onUpdated,
      fetchFilesOverride: fetchFilesOverride,
      updateStatusOverride: updateStatusOverride,
    ),
  );
}

class BankerFreshFilesPopup extends StatefulWidget {
  final VoidCallback? onUpdated;
  final BankerFilesFetcher? fetchFilesOverride;
  final BankerFileStatusUpdater? updateStatusOverride;

  const BankerFreshFilesPopup({
    super.key,
    this.onUpdated,
    this.fetchFilesOverride,
    this.updateStatusOverride,
  });

  @override
  State<BankerFreshFilesPopup> createState() => _BankerFreshFilesPopupState();
}

class _BankerFreshFilesPopupState extends State<BankerFreshFilesPopup> {
  final GlobalKey<BankerSharedFilesViewState> _listKey = GlobalKey<BankerSharedFilesViewState>();

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final dialogHeight = (screenSize.height * 0.84).clamp(420.0, 760.0);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      backgroundColor: const Color(0xFFF4F6F9),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 680, maxHeight: dialogHeight),
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF093A7A), Color(0xFF13549E)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.folder_shared_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fetch Fresh Files from Dhankund',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'CRM forwarded loan files ready for your processing',
                          style: TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh, color: Colors.white),
                    tooltip: 'Refresh Files',
                    onPressed: () => _listKey.currentState?.loadFiles(),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: BankerSharedFilesView(
                key: _listKey,
                onUpdated: widget.onUpdated,
                fetchFilesOverride: widget.fetchFilesOverride,
                updateStatusOverride: widget.updateStatusOverride,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BankerNewCustomersScreen extends StatefulWidget {
  const BankerNewCustomersScreen({super.key});

  @override
  State<BankerNewCustomersScreen> createState() => _BankerNewCustomersScreenState();
}

class _BankerNewCustomersScreenState extends State<BankerNewCustomersScreen> {
  final GlobalKey<BankerSharedFilesViewState> _listKey = GlobalKey<BankerSharedFilesViewState>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: Color(0xFF093A7A)),
        title: const Text(
          'NEW CUSTOMER FOR YOU',
          style: TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 17),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Leads',
            onPressed: () => _listKey.currentState?.loadFiles(),
          ),
        ],
      ),
      body: BankerSharedFilesView(key: _listKey),
    );
  }
}

class BankerSharedFilesView extends StatefulWidget {
  final VoidCallback? onUpdated;
  final BankerFilesFetcher? fetchFilesOverride;
  final BankerFileStatusUpdater? updateStatusOverride;

  const BankerSharedFilesView({
    super.key,
    this.onUpdated,
    this.fetchFilesOverride,
    this.updateStatusOverride,
  });

  @override
  State<BankerSharedFilesView> createState() => BankerSharedFilesViewState();
}

class BankerSharedFilesViewState extends State<BankerSharedFilesView> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _allFiles = [];
  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    loadFiles();
  }

  Future<void> loadFiles() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = widget.fetchFilesOverride != null
          ? await widget.fetchFilesOverride!()
          : await _api.fetchBankerSharedFiles();
      if (!mounted) return;
      setState(() {
        _allFiles = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredFiles {
    if (_selectedFilter == 'All') return _allFiles;
    return _allFiles.where((f) {
      final s = (f['status'] ?? 'New').toString().toLowerCase();
      return s == _selectedFilter.toLowerCase();
    }).toList();
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'new':
        return const Color(0xFFE67E22);
      case 'in review':
      case 'in progress':
        return const Color(0xFF2980B9);
      case 'sanctioned':
      case 'approved':
        return const Color(0xFF27AE60);
      case 'disbursed':
        return const Color(0xFF16A085);
      case 'rejected':
        return const Color(0xFFC0392B);
      default:
        return const Color(0xFF7F8C8D);
    }
  }

  String _formatCurrency(dynamic amount) {
    if (amount == null) return '₹0/-';
    final num val = (amount is num) ? amount : (num.tryParse(amount.toString()) ?? 0);
    final int intVal = val.round();
    final String s = intVal.abs().toString();
    if (s.length <= 3) return '₹$s/-';
    final String lastThree = s.substring(s.length - 3);
    String otherNumbers = s.substring(0, s.length - 3);
    final List<String> parts = [];
    while (otherNumbers.length > 2) {
      parts.insert(0, otherNumbers.substring(otherNumbers.length - 2));
      otherNumbers = otherNumbers.substring(0, otherNumbers.length - 2);
    }
    if (otherNumbers.isNotEmpty) parts.insert(0, otherNumbers);
    return '₹${parts.join(',')},$lastThree/-';
  }

  void _callCustomer(String mobile) async {
    final clean = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not initiate call')));
      }
    }
  }

  void _whatsappCustomer(String mobile, String name, String leadId) async {
    String clean = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.length == 10) clean = '91$clean';
    final text = Uri.encodeComponent('Hello $name, I received your loan application (Lead ID: $leadId) from Dhankund.');
    final uri = Uri.parse('https://wa.me/$clean?text=$text');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open WhatsApp')));
      }
    }
  }

  void _openDocument(String? url) async {
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No document uploaded for this lead')));
      return;
    }
    final uri = Uri.parse(url);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error opening document: $e')));
      }
    }
  }

  void _showStatusDialog(Map<String, dynamic> file) {
    final id = (file['id'] ?? '').toString();
    String currentStatus = (file['status'] ?? 'New').toString();
    final remarksCtrl = TextEditingController(text: (file['banker_remarks'] ?? '').toString());
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 20, right: 20, top: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Process File & Update Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
              Text('Lead ID: ${file['lead_id'] ?? ''}', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
              const SizedBox(height: 16),
              const Text('Processing Stage', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: ['New', 'In Review', 'Sanctioned', 'Disbursed', 'Rejected'].map((s) {
                  final isSelected = currentStatus.toLowerCase() == s.toLowerCase();
                  return ChoiceChip(
                    label: Text(s),
                    selected: isSelected,
                    selectedColor: _getStatusColor(s).withOpacity(0.2),
                    labelStyle: TextStyle(
                      color: isSelected ? _getStatusColor(s) : Colors.black87,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: (val) {
                      if (val) setSheetState(() => currentStatus = s);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text('Banker Remarks / Reference ID', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              TextField(
                controller: remarksCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Enter sanction notes, loan application number, or requirements...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF093A7A),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          setSheetState(() => isSaving = true);
                          try {
                            final remarks = remarksCtrl.text.trim();
                            if (widget.updateStatusOverride != null) {
                              await widget.updateStatusOverride!(id, currentStatus, remarks: remarks);
                            } else {
                              await _api.updateBankerSharedFileStatus(id, currentStatus, remarks: remarks);
                            }
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (mounted) {
                              loadFiles();
                              widget.onUpdated?.call();
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                const SnackBar(content: Text('File status updated successfully!')),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isSaving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(content: Text('Failed to update status: $e')),
                              );
                            }
                          }
                        },
                  child: isSaving
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Save & Update', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', 'New', 'In Review', 'Sanctioned', 'Disbursed', 'Rejected'].map((filter) {
                final isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(filter),
                    selected: isSelected,
                    selectedColor: const Color(0xFF093A7A).withOpacity(0.12),
                    labelStyle: TextStyle(
                      color: isSelected ? const Color(0xFF093A7A) : Colors.grey[700],
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 12,
                    ),
                    onSelected: (val) {
                      setState(() => _selectedFilter = filter);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFFEFEFEF)),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF093A7A)))
              : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
                            const SizedBox(height: 12),
                            Text('Error: $_error', textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                            const SizedBox(height: 16),
                            ElevatedButton(onPressed: loadFiles, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    )
                  : _filteredFiles.isEmpty
                      ? RefreshIndicator(
                          onRefresh: loadFiles,
                          child: ListView(
                            padding: const EdgeInsets.all(32),
                            children: [
                              const SizedBox(height: 40),
                              Icon(Icons.folder_open_outlined, size: 68, color: Colors.grey[300]),
                              const SizedBox(height: 16),
                              const Text(
                                'No Fresh Files from Dhankund Yet',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF2C3E50)),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Whenever Dhankund CRM forwards customer loan files to your account, they will appear right here for quick review and processing.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey[600], fontSize: 13, height: 1.4),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: loadFiles,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(14),
                            itemCount: _filteredFiles.length,
                            itemBuilder: (context, index) => _buildCustomerCard(_filteredFiles[index]),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildCustomerCard(Map<String, dynamic> file) {
    final status = (file['status'] ?? 'New').toString();
    final statusColor = _getStatusColor(status);
    final leadId = (file['lead_id'] ?? '').toString();
    final customerName = (file['customer_name'] ?? 'Customer').toString();
    final customerMobile = (file['customer_mobile'] ?? '').toString();
    final loanType = (file['loan_type'] ?? 'Personal Loan').toString();
    final loanAmount = file['loan_amount'];
    final cibil = file['cibil_score'];
    final employment = (file['employment_type'] ?? '').toString();
    final city = (file['city'] ?? '').toString();
    final docUrl = (file['document_url'] ?? '').toString();
    final notes = (file['policy_notes'] ?? '').toString();
    final remarks = (file['banker_remarks'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(color: const Color(0xFFE8EEF5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF093A7A).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Lead: $leadId',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF093A7A),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    status,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF093A7A).withOpacity(0.1),
                  child: Text(
                    customerName.isNotEmpty ? customerName[0].toUpperCase() : 'C',
                    style: const TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(customerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1E293B))),
                      if (city.isNotEmpty)
                        Text(city, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                    ],
                  ),
                ),
                if (customerMobile.isNotEmpty) ...[
                  IconButton(
                    icon: const Icon(Icons.phone, color: Color(0xFF093A7A), size: 20),
                    tooltip: 'Call Customer',
                    onPressed: () => _callCustomer(customerMobile),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chat_bubble, color: Color(0xFF27AE60), size: 20),
                    tooltip: 'WhatsApp Customer',
                    onPressed: () => _whatsappCustomer(customerMobile, customerName, leadId),
                  ),
                ],
              ],
            ),
            const Divider(height: 20, color: Color(0xFFF1F5F9)),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Loan Type', style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                      const SizedBox(height: 2),
                      Text(loanType, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E293B))),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Requested Amount', style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                      const SizedBox(height: 2),
                      Text(_formatCurrency(loanAmount), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF27AE60))),
                    ],
                  ),
                ),
                if (cibil != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey[300]!),
                    ),
                    child: Column(
                      children: [
                        const Text('CIBIL', style: TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
                        Text('$cibil', style: const TextStyle(color: Color(0xFF093A7A), fontWeight: FontWeight.bold, fontSize: 14)),
                      ],
                    ),
                  ),
              ],
            ),
            if (employment.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Employment: $employment', style: TextStyle(color: Colors.grey[700], fontSize: 12)),
            ],
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Text('Policy Match Note: $notes', style: const TextStyle(color: Color(0xFF92400E), fontSize: 11)),
              ),
            ],
            if (remarks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Text('Your Remarks: $remarks', style: const TextStyle(color: Color(0xFF166534), fontSize: 11)),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                if (docUrl.isNotEmpty) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF093A7A)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _openDocument(docUrl),
                      icon: const Icon(Icons.description, size: 16, color: Color(0xFF093A7A)),
                      label: const Text('View Documents', style: TextStyle(color: Color(0xFF093A7A), fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF093A7A),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _showStatusDialog(file),
                    icon: const Icon(Icons.edit, size: 16, color: Colors.white),
                    label: const Text('Process / Update', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
