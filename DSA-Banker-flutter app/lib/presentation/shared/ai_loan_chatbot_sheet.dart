import 'package:flutter/material.dart';
import 'package:my_flutter_app/services/api_service.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';

class AiLoanChatbotSheet extends StatefulWidget {
  const AiLoanChatbotSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AiLoanChatbotSheet(),
    );
  }

  @override
  State<AiLoanChatbotSheet> createState() => _AiLoanChatbotSheetState();
}

class _ChatEntry {
  final bool isUser;
  final String text;
  const _ChatEntry({required this.isUser, required this.text});
}

class _AiLoanChatbotSheetState extends State<AiLoanChatbotSheet> {
  final ApiService _api = ApiService();
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  final List<_ChatEntry> _messages = [];
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    final hi = AppLocaleController.isHindi;
    _messages.add(
      _ChatEntry(
        isUser: false,
        text: hi
            ? 'नमस्ते! मैं धनकुंड AI लोन सहायक हूँ।\nआप पर्सनल, बिज़नेस, होम, मॉर्गेज, कार लोन, आवश्यक दस्तावेज़, CIBIL स्कोर या EMI से जुड़ा कोई भी प्रश्न पूछ सकते हैं।'
            : 'Hello! I am Dhankund AI Loan Assistant.\nAsk me anything about Personal, Business, Home, Mortgage, Car Loans, Required Documents, CIBIL Score, or EMI!',
      ),
    );
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _offlineFallbackReply(String question, bool hi) {
    final ql = question.toLowerCase();
    if (ql.contains('document') || ql.contains('दस्तावेज') || ql.contains('दस्तावेज़')) {
      return hi
          ? 'सामान्य दस्तावेज़: पैन, आधार, फोटो, सैलरीड हेतु 3 माह की सैलरी स्लिप व 6 माह बैंकिंग; बिज़नेस हेतु 2-3 वर्ष का ITR, GST/उद्यम एवं 12 माह करंट अकाउंट स्टेटमेंट।'
          : 'Standard Documents: PAN, Aadhaar, Photo; Salaried: 3 months salary slips & 6 months bank statement; Self-Employed: 2-3 yrs ITR, GST/Udyam & 12 months current account banking.';
    }
    if (ql.contains('cibil') || ql.contains('सिबिल')) {
      return hi
          ? '750+ CIBIL स्कोर पर सर्वश्रेष्ठ ब्याज दर मिलती है। 700+ अधिकांश प्राइम बैंकों में स्वीकृत है तथा 650+ कुछ NBFC व अफ़ोर्डेबल हाउसिंग में संभव है।'
          : 'A 750+ CIBIL score gets the best rates. 700+ works for most Prime Banks, while 650+ / NTC can be funded via select NBFCs & Affordable HFCs.';
    }
    return hi
        ? 'अभी नेटवर्क व्यस्त है। आप पर्सनल, बिज़नेस, होम या मॉर्गेज लोन की तुरंत सहायता के लिए 9669084666 पर कॉल कर सकते हैं या पुनः प्रयास करें।'
        : 'Network is currently busy. Please retry or call Dhankund Loan Helpline at 9669084666 for instant assistance.';
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;
    if (preset == null) _inputCtrl.clear();

    setState(() {
      _messages.add(_ChatEntry(isUser: true, text: text));
      _isSending = true;
    });
    _scrollToBottom();

    final hi = AppLocaleController.isHindi;
    try {
      final reply = await _api.askLoanAiChatbot(text, lang: hi ? 'hi' : 'en');
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatEntry(
            isUser: false,
            text: reply.isNotEmpty ? reply : _offlineFallbackReply(text, hi),
          ),
        );
        _isSending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatEntry(isUser: false, text: _offlineFallbackReply(text, hi)));
        _isSending = false;
      });
    }
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final hi = AppLocaleController.isHindi;
    final quickPrompts = hi
        ? const [
            'पर्सनल लोन के दस्तावेज़ क्या हैं?',
            'बिज़नेस लोन की पात्रता बताएं',
            'होम लोन में कितना LTV मिलता है?',
            'न्यूनतम CIBIL स्कोर कितना चाहिए?',
            'EMI कैसे कैलकुलेट होती है?',
          ]
        : const [
            'Personal Loan required documents?',
            'Business Loan eligibility?',
            'Home Loan LTV & tenure?',
            'Minimum CIBIL score required?',
            'How is loan EMI calculated?',
          ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: const BoxDecoration(
          color: Color(0xFFF8FAFC),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF093A7A), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.smart_toy_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hi ? 'धनकुंड AI लोन सहायक' : 'Dhankund AI Loan Assistant',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        Text(
                          hi ? 'लोन से जुड़ा कोई भी सवाल पूछें (24×7)' : 'Ask any loan query instantly (24×7)',
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Quick Suggestion Chips
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: quickPrompts
                      .map(
                        (prompt) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ActionChip(
                            label: Text(prompt, style: const TextStyle(fontSize: 12, color: Color(0xFF093A7A), fontWeight: FontWeight.w600)),
                            backgroundColor: const Color(0xFF093A7A).withOpacity(0.08),
                            side: BorderSide(color: const Color(0xFF093A7A).withOpacity(0.2)),
                            onPressed: _isSending ? null : () => _sendMessage(prompt),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),

            // Messages
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(14),
                itemCount: _messages.length + (_isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_isSending && index == _messages.length) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF093A7A))),
                            const SizedBox(width: 8),
                            Text(hi ? 'जवाब तैयार हो रहा है...' : 'Thinking...', style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
                          ],
                        ),
                      ),
                    );
                  }

                  final msg = _messages[index];
                  return Align(
                    alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(
                        color: msg.isUser ? const Color(0xFF093A7A) : Colors.white,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(16),
                          topRight: const Radius.circular(16),
                          bottomLeft: Radius.circular(msg.isUser ? 16 : 4),
                          bottomRight: Radius.circular(msg.isUser ? 4 : 16),
                        ),
                        border: msg.isUser ? null : Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 6, offset: const Offset(0, 2)),
                        ],
                      ),
                      child: Text(
                        msg.text.replaceAll('**', ''),
                        style: TextStyle(
                          color: msg.isUser ? Colors.white : const Color(0xFF1E293B),
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Input Box
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendMessage(),
                        decoration: InputDecoration(
                          hintText: hi ? 'लोन से जुड़ा सवाल लिखें...' : 'Ask anything about loans...',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: const Color(0xFF093A7A),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _isSending ? null : () => _sendMessage(),
                        child: const Padding(
                          padding: EdgeInsets.all(12),
                          child: Icon(Icons.send_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
