import 'package:flutter/material.dart';
import 'package:my_flutter_app/services/app_locale_controller.dart';

class LoanDocumentItem {
  final String titleEn;
  final String titleHi;
  final String detailEn;
  final String detailHi;

  const LoanDocumentItem({
    required this.titleEn,
    required this.titleHi,
    required this.detailEn,
    required this.detailHi,
  });
}

/// Returns the required documents list for any Dhankund loan category.
List<LoanDocumentItem> requiredDocumentsForLoanType(String loanType) {
  final t = loanType.trim().toLowerCase();

  if (t.contains('personal')) {
    return const [
      LoanDocumentItem(
        titleEn: 'KYC Identity & Address Proof',
        titleHi: 'केवाईसी पहचान व पता प्रमाण',
        detailEn: 'PAN Card, Aadhaar Card & 2 recent passport-size photographs',
        detailHi: 'पैन कार्ड, आधार कार्ड एवं 2 हालिया पासपोर्ट साइज़ फ़ोटो',
      ),
      LoanDocumentItem(
        titleEn: 'Latest 3 Months Salary Slips',
        titleHi: 'पिछले 3 माह की सैलरी स्लिप',
        detailEn: 'System-generated salary slips from current employer',
        detailHi: 'वर्तमान कंपनी की पिछले 3 माह की सैलरी स्लिप',
      ),
      LoanDocumentItem(
        titleEn: '6 Months Salary Bank Statement',
        titleHi: '6 माह का सैलरी बैंक स्टेटमेंट',
        detailEn: 'Official PDF statement showing regular salary credits',
        detailHi: 'सैलरी क्रेडिट दर्शाने वाला 6 माह का आधिकारिक PDF स्टेटमेंट',
      ),
      LoanDocumentItem(
        titleEn: 'Form-16 / Employment Proof',
        titleHi: 'फॉर्म-16 एवं रोज़गार प्रमाण',
        detailEn: 'Latest Form-16, Company ID Card, Official Email ID or Appointment Letter',
        detailHi: 'नवीनतम फॉर्म-16, कंपनी ID कार्ड, ऑफ़िशियल ईमेल या जॉइनिंग लेटर',
      ),
      LoanDocumentItem(
        titleEn: 'Current Residence Proof (If different)',
        titleHi: 'वर्तमान निवास प्रमाण (यदि आधार से अलग हो)',
        detailEn: 'Latest Electricity Bill, Rent Agreement, or Utility Bill',
        detailHi: 'बिजली बिल, रेंट एग्रीमेंट या यूटिलिटी बिल',
      ),
      LoanDocumentItem(
        titleEn: 'Existing Loan Details (If any)',
        titleHi: 'मौजूदा लोन विवरण (यदि कोई हो)',
        detailEn: 'Running EMI repayment schedule / Sanction letters',
        detailHi: 'वर्तमान में चल रहे लोन का सैंक्शन लेटर / EMI विवरण',
      ),
    ];
  }

  if (t.contains('business')) {
    return const [
      LoanDocumentItem(
        titleEn: 'Applicant & Co-Applicant KYC',
        titleHi: 'आवेदक व सह-आवेदक केवाईसी',
        detailEn: 'PAN Card, Aadhaar Card & Passport Photo of Proprietor / Partners / Directors',
        detailHi: 'प्रोप्राइटर / पार्टनर्स / डायरेक्टर्स के पैन, आधार व फ़ोटो',
      ),
      LoanDocumentItem(
        titleEn: 'Business Registration & Vintage (2–3 Yrs)',
        titleHi: 'बिज़नेस रजिस्ट्रेशन व विंटेज प्रमाण (2–3 वर्ष)',
        detailEn: 'GST Certificate, Udyam Registration, Gumasta / Shop Act, Partnership Deed or MOA/AOA',
        detailHi: 'GST सर्टिफ़िकेट, उद्यम रजिस्ट्रेशन, गुमास्ता / शॉप एक्ट या पार्टनरशिप डीड / MOA-AOA',
      ),
      LoanDocumentItem(
        titleEn: 'Last 2–3 Years ITR & Financials',
        titleHi: 'पिछले 2–3 वर्षों का ITR एवं वित्तीय विवरण',
        detailEn: 'ITR with Computation of Income, Balance Sheet & P&L Statement (CA certified)',
        detailHi: 'ITR, कम्प्यूटेशन, बैलेंस शीट एवं P&L स्टेटमेंट (CA प्रमाणित)',
      ),
      LoanDocumentItem(
        titleEn: '12 Months Bank Statement',
        titleHi: '12 माह का बैंक स्टेटमेंट',
        detailEn: 'Latest 12 months Current / CC / OD / Primary Business Bank Account PDF statement',
        detailHi: 'पिछले 12 माह का करंट / CC / OD बिज़नेस बैंक अकाउंट PDF स्टेटमेंट',
      ),
      LoanDocumentItem(
        titleEn: 'Residence or Office Ownership Proof',
        titleHi: 'घर या ऑफिस स्वामित्व प्रमाण',
        detailEn: 'Electricity Bill, Registry copy, or Property Tax receipt (Own house or business premises)',
        detailHi: 'बिजली बिल, रजिस्ट्री या प्रॉपर्टी टैक्स रसीद (स्वामित्व प्रमाण हेतु)',
      ),
      LoanDocumentItem(
        titleEn: 'GST Returns (GSTR-3B) & Existing Loans',
        titleHi: 'GST रिटर्न (GSTR-3B) व मौजूदा लोन विवरण',
        detailEn: 'Last 12 months GST returns & existing loan sanction letters if applicable',
        detailHi: 'पिछले 12 माह का GST रिटर्न तथा वर्तमान लोन विवरण',
      ),
    ];
  }

  if (t.contains('home')) {
    return const [
      LoanDocumentItem(
        titleEn: 'Applicant & Co-Applicant KYC',
        titleHi: 'आवेदक व सह-आवेदक केवाईसी',
        detailEn: 'PAN Card, Aadhaar Card, Passport Photos & Marriage Certificate (if spouse co-applicant)',
        detailHi: 'पैन कार्ड, आधार कार्ड व पासपोर्ट फ़ोटो (आवेदक एवं सह-आवेदक)',
      ),
      LoanDocumentItem(
        titleEn: 'Income Proof (Salaried)',
        titleHi: 'आय प्रमाण (सैलरीड हेतु)',
        detailEn: 'Latest 3 months Salary Slips, 2 years Form-16 & 6 months Salary Bank Statement',
        detailHi: '3 माह की सैलरी स्लिप, 2 वर्ष का फॉर्म-16 एवं 6 माह का सैलरी बैंक स्टेटमेंट',
      ),
      LoanDocumentItem(
        titleEn: 'Income Proof (Self-Employed / Business)',
        titleHi: 'आय प्रमाण (स्व-रोज़गार / बिज़नेस हेतु)',
        detailEn: '2–3 years ITR with Balance Sheet & P&L, Business Proof (GST/Udyam), 12 months Banking',
        detailHi: '2–3 वर्ष का ITR, बैलेंस शीट/P&L, बिज़नेस प्रमाण (GST/उद्यम) एवं 12 माह बैंकिंग',
      ),
      LoanDocumentItem(
        titleEn: 'Property Title & Chain Documents',
        titleHi: 'प्रॉपर्टी मालिकाना व चेन दस्तावेज़',
        detailEn: 'Agreement to Sell / Sale Deed chain, Diversion, Approved Map, Building Permission, Tax Receipt',
        detailHi: 'सेल एग्रीमेंट / रजिस्ट्री चेन, डायवर्ज़न, नक्शा पास, बिल्डिंग परमिशन व टैक्स रसीद',
      ),
      LoanDocumentItem(
        titleEn: 'Builder / Construction Estimate (If applicable)',
        titleHi: 'बिल्डर आवंटन / निर्माण एस्टीमेट (यदि लागू हो)',
        detailEn: 'Allotment Letter, Payment Receipts, Builder NOC or Architect Construction Estimate',
        detailHi: 'अलॉटमेंट लेटर, भुगतान रसीदें, बिल्डर NOC या निर्माण एस्टीमेट',
      ),
    ];
  }

  if (t.contains('mortgage') || t.contains('lap')) {
    return const [
      LoanDocumentItem(
        titleEn: 'KYC of All Property Owners & Applicants',
        titleHi: 'सभी प्रॉपर्टी मालिकों व आवेदकों की केवाईसी',
        detailEn: 'PAN Card, Aadhaar Card, Photographs & Residence Proof',
        detailHi: 'पैन कार्ड, आधार कार्ड, पासपोर्ट फ़ोटो एवं निवास प्रमाण',
      ),
      LoanDocumentItem(
        titleEn: 'Income & Banking Proof',
        titleHi: 'आय एवं बैंकिंग प्रमाण',
        detailEn: 'Salaried: 3m Slips, Form-16, 6m Banking • Business: 2–3 yrs ITR/Financials, GST/Udyam, 12m Banking',
        detailHi: 'सैलरीड: 3 माह स्लिप, फॉर्म-16, 6 माह बैंकिंग • बिज़नेस: 2–3 वर्ष ITR, GST/उद्यम, 12 माह बैंकिंग',
      ),
      LoanDocumentItem(
        titleEn: 'Complete Property Chain Papers',
        titleHi: 'संपूर्ण प्रॉपर्टी दस्तावेज़ चेन',
        detailEn: 'Registered Sale Deed / Registry, Link Deeds, Diversion Order, Khasra/B1, Approved Map',
        detailHi: 'रजिस्ट्री / सेल डीड, लिंक डीड्स, डायवर्ज़न आदेश, खसरा/B1 एवं स्वीकृत नक्शा',
      ),
      LoanDocumentItem(
        titleEn: 'Latest Utility & Municipal Tax Receipts',
        titleHi: 'नवीनतम बिजली बिल व नगर निगम टैक्स रसीद',
        detailEn: 'Latest Property Tax receipt & Electricity Bill of the mortgaged property',
        detailHi: 'गिरवी रखी जाने वाली संपत्ति का नवीनतम टैक्स एवं बिजली बिल',
      ),
      LoanDocumentItem(
        titleEn: 'Existing Loan Sanction / Rental Agreements',
        titleHi: 'मौजूदा लोन सैंक्शन / किराया अनुबंध (यदि हो)',
        detailEn: 'Track record of existing loans & registered rent agreements if claiming rental income',
        detailHi: 'चल रहे लोन का विवरण व किराया आय हेतु रेंट एग्रीमेंट',
      ),
    ];
  }

  if (t.contains('credit card')) {
    return const [
      LoanDocumentItem(
        titleEn: 'PAN Card & Aadhaar Card',
        titleHi: 'पैन कार्ड एवं आधार कार्ड',
        detailEn: 'Mandatory KYC documents linked with active mobile number',
        detailHi: 'मोबाइल नंबर से लिंक पैन कार्ड व आधार कार्ड',
      ),
      LoanDocumentItem(
        titleEn: 'Income Proof',
        titleHi: 'आय प्रमाण',
        detailEn: 'Salaried: Latest 2–3 months Salary Slips • Self-Employed: Latest ITR with Computation',
        detailHi: 'सैलरीड: 2–3 माह की सैलरी स्लिप • स्व-रोज़गार: नवीनतम ITR',
      ),
      LoanDocumentItem(
        titleEn: '3 Months Bank Statement / Card-to-Card',
        titleHi: '3 माह का बैंक स्टेटमेंट / मौजूदा कार्ड स्टेटमेंट',
        detailEn: 'Latest bank statement OR existing credit card statement (for Card-to-Card eligibility)',
        detailHi: '3 माह का बैंक स्टेटमेंट अथवा मौजूदा क्रेडिट कार्ड स्टेटमेंट',
      ),
    ];
  }

  if (t.contains('commercial vehicle') || t.contains('cv')) {
    return const [
      LoanDocumentItem(
        titleEn: 'Applicant & Guarantor KYC',
        titleHi: 'आवेदक व गारंटर की केवाईसी',
        detailEn: 'PAN Card, Aadhaar Card, Passport Photos & Residence Ownership Proof',
        detailHi: 'पैन कार्ड, आधार कार्ड, फ़ोटो एवं निवास स्वामित्व प्रमाण',
      ),
      LoanDocumentItem(
        titleEn: '6 Months Bank Statement & Income Proof',
        titleHi: '6 माह का बैंक स्टेटमेंट व आय प्रमाण',
        detailEn: 'Latest 6 months Bank Statement, ITR (if available), and Fleet/Work Orders',
        detailHi: 'पिछले 6 माह का बैंक स्टेटमेंट, ITR एवं ट्रांसपोर्ट कार्य अनुबंध',
      ),
      LoanDocumentItem(
        titleEn: 'Vehicle Quotation / RC & Insurance',
        titleHi: 'वाहन कोटेशन / आरसी एवं बीमा',
        detailEn: 'New CV: Dealer Proforma Invoice • Used/Refinance: RC Copy, Valid Insurance, Permit & Fitness',
        detailHi: 'नया वाहन: डीलर कोटेशन • पुराना वाहन: RC कॉपी, इंश्योरेंस, परमिट व फिटनेस',
      ),
      LoanDocumentItem(
        titleEn: 'Existing Fleet / Track Record',
        titleHi: 'मौजूदा वाहन / लोन ट्रैक रिकॉर्ड',
        detailEn: 'Copies of existing commercial vehicle RCs & running loan repayment track (if any)',
        detailHi: 'पहले से मौजूद कमर्शियल वाहनों की RC एवं लोन ट्रैक विवरण',
      ),
    ];
  }

  if (t.contains('car')) {
    return const [
      LoanDocumentItem(
        titleEn: 'KYC Identity & Address Proof',
        titleHi: 'केवाईसी पहचान व पता प्रमाण',
        detailEn: 'PAN Card, Aadhaar Card & 2 Passport Photographs',
        detailHi: 'पैन कार्ड, आधार कार्ड एवं 2 पासपोर्ट फ़ोटो',
      ),
      LoanDocumentItem(
        titleEn: 'Income Proof',
        titleHi: 'आय प्रमाण',
        detailEn: 'Salaried: 3 months Salary Slips & Form-16 • Self-Employed: 2 years ITR & Business Proof',
        detailHi: 'सैलरीड: 3 माह सैलरी स्लिप व फॉर्म-16 • स्व-रोज़गार: 2 वर्ष ITR व बिज़नेस प्रमाण',
      ),
      LoanDocumentItem(
        titleEn: '6 Months Bank Statement',
        titleHi: '6 माह का बैंक स्टेटमेंट',
        detailEn: 'Latest 6 months primary bank account statement (PDF)',
        detailHi: 'पिछले 6 माह का मुख्य बैंक अकाउंट स्टेटमेंट (PDF)',
      ),
      LoanDocumentItem(
        titleEn: 'Car Quotation / Used Car RC',
        titleHi: 'कार कोटेशन / पुरानी कार की आरसी',
        detailEn: 'New Car: Dealer Proforma Quotation • Used Car: RC Copy & Comprehensive Insurance',
        detailHi: 'नई कार: डीलर कोटेशन • पुरानी कार: RC कॉपी व इंश्योरेंस',
      ),
    ];
  }

  if (t.contains('transfer') || t.contains('bt')) {
    return const [
      LoanDocumentItem(
        titleEn: 'Applicant & Co-Applicant KYC',
        titleHi: 'आवेदक व सह-आवेदक केवाईसी',
        detailEn: 'PAN Card, Aadhaar Card & Passport Photographs',
        detailHi: 'पैन कार्ड, आधार कार्ड एवं पासपोर्ट फ़ोटो',
      ),
      LoanDocumentItem(
        titleEn: 'Existing Loan Sanction & Foreclosure Letter',
        titleHi: 'वर्तमान लोन सैंक्शन एवं फोरक्लोज़र लेटर',
        detailEn: 'Original Sanction Letter, Foreclosure / Outstanding Statement & 12m Repayment Track',
        detailHi: 'मूल सैंक्शन लेटर, फोरक्लोज़र स्टेटमेंट एवं पिछले 12 माह का रीपेमेंट ट्रैक',
      ),
      LoanDocumentItem(
        titleEn: 'List of Documents (LOD) from Current Bank',
        titleHi: 'वर्तमान बैंक से LOD (दस्तावेज़ सूची)',
        detailEn: 'LOD confirming original property/collateral papers held by existing lender + photocopies',
        detailHi: 'वर्तमान बैंक में जमा मूल प्रॉपर्टी दस्तावेज़ों की LOD सूची व छायाप्रति',
      ),
      LoanDocumentItem(
        titleEn: 'Latest Income & Banking Proof',
        titleHi: 'नवीनतम आय एवं बैंकिंग प्रमाण',
        detailEn: 'Salaried: 3m Salary Slips & 6m Banking • Business: 2 yrs ITR & 12m Bank Statement',
        detailHi: 'सैलरीड: 3 माह स्लिप व 6 माह बैंकिंग • बिज़नेस: 2 वर्ष ITR व 12 माह बैंकिंग',
      ),
    ];
  }

  return const [
    LoanDocumentItem(
      titleEn: 'KYC Identity & Address Proof',
      titleHi: 'केवाईसी पहचान व पता प्रमाण',
      detailEn: 'PAN Card, Aadhaar Card & 2 Passport-size Photographs',
      detailHi: 'पैन कार्ड, आधार कार्ड एवं 2 पासपोर्ट फ़ोटो',
    ),
    LoanDocumentItem(
      titleEn: 'Income Proof',
      titleHi: 'आय प्रमाण',
      detailEn: 'Salaried: 3m Salary Slips & Form-16 • Self-Employed: 2–3 yrs ITR & Business Proof',
      detailHi: 'सैलरीड: 3 माह सैलरी स्लिप व फॉर्म-16 • बिज़नेस: 2–3 वर्ष ITR व बिज़नेस प्रमाण',
    ),
    LoanDocumentItem(
      titleEn: 'Bank Statement',
      titleHi: 'बैंक स्टेटमेंट',
      detailEn: 'Latest 6 to 12 months primary bank account PDF statement',
      detailHi: 'पिछले 6 से 12 माह का बैंक स्टेटमेंट (PDF)',
    ),
  ];
}

class LoanRequiredDocumentsCard extends StatelessWidget {
  final String loanType;
  final bool initiallyExpanded;

  const LoanRequiredDocumentsCard({
    super.key,
    required this.loanType,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppLocaleController.current,
      builder: (context, _, __) {
        final hi = AppLocaleController.isHindi;
        final docs = requiredDocumentsForLoanType(loanType);

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF093A7A).withOpacity(0.2)),
            boxShadow: const [
              BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, 3)),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
              initiallyExpanded: initiallyExpanded,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFF093A7A).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.checklist_rtl_rounded, color: Color(0xFF093A7A), size: 22),
              ),
              title: Text(
                hi ? '$loanType के आवश्यक दस्तावेज़' : 'Required Documents ($loanType)',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF093A7A),
                ),
              ),
              subtitle: Text(
                hi
                    ? 'पूरी सूची देखने के लिए टैप करें (${docs.length} आवश्यक दस्तावेज़)'
                    : 'Tap to view complete checklist (${docs.length} key documents)',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              children: [
                const Divider(height: 12, color: Color(0xFFE2E8F0)),
                ...List.generate(docs.length, (index) {
                  final item = docs[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: const Color(0xFF27AE60).withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hi ? item.titleHi : item.titleEn,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                hi ? item.detailHi : item.detailEn,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
            ),
          ),
        );
      },
    );
  }
}
