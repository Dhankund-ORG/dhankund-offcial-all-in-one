import { all, first, run, insertRow, updateRow, nowIso, randomId } from './db.js';

let appFeaturesSchemaEnsured = false;

export async function ensureAppFeaturesSchema(env) {
  if (appFeaturesSchemaEnsured || !env || !env.DB) return;
  try {
    await run(env, `CREATE TABLE IF NOT EXISTS bank_codes (
      id TEXT PRIMARY KEY,
      bank_name TEXT NOT NULL,
      code TEXT NOT NULL,
      product_type TEXT,
      branch_city TEXT,
      rm_name TEXT,
      rm_mobile TEXT,
      remarks TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      display_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_bank_codes_active ON bank_codes (is_active, display_order, bank_name)');

    await run(env, `CREATE TABLE IF NOT EXISTS app_promo_videos (
      id TEXT PRIMARY KEY,
      title TEXT,
      subtitle TEXT,
      video_url TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )`);
    await run(env, 'CREATE INDEX IF NOT EXISTS idx_app_promo_videos_active ON app_promo_videos (is_active, updated_at DESC)');

    appFeaturesSchemaEnsured = true;
  } catch (err) {
    console.error('ensureAppFeaturesSchema warning:', err);
  }
}

/**
 * Pure, grounded Dhankund Loan AI Knowledge Engine.
 * Supports both Hindi (Devanagari / Hinglish) and English questions using live
 * D1 bank_policies + structured Dhankund loan underwriting & document guidelines.
 */
export function buildGroundedLoanReply(rawQuestion, options = {}) {
  const q = String(rawQuestion || '').trim();
  const ql = q.toLowerCase();
  const prefersHindi = options.lang === 'hi' ||
    /[\u0900-\u097F]/.test(q) ||
    /\b(kya|kaise|kitna|kitni|chahiye|batao|bataiye|dastavez|karz|byaj|byaaj|sharte|lagte|lagega|milta|milega|hota|hai|he|mein|me|aur|ya|liye|ke|ki|ka)\b/i.test(ql);

  const policies = Array.isArray(options.policies) ? options.policies : [];
  const bankCodes = Array.isArray(options.bankCodes) ? options.bankCodes : [];

  // 1. Match specific bank name mentioned in query against live bank_policies
  const matchedPolicies = policies.filter((p) => {
    const bank = String(p.bank_name || '').trim().toLowerCase();
    return bank.length >= 3 && ql.includes(bank);
  });

  // 2. Match loan category (separate ASCII word boundaries from Devanagari script)
  const isPersonal = /\b(personal|pl|salaried loan)\b|(व्यक्तिगत|पर्सनल)/i.test(ql);
  const isBusiness = /\b(business|bl|msme|udyam|vyapar)\b|(व्यापार|बिजनेस|बिज़नेस)/i.test(ql);
  const isHome = /\b(home|housing|flat|house|ghar)\b|(होम|गृह|मकान)/i.test(ql);
  const isLap = /\b(lap|mortgage|property|plot)\b|(मॉर्गेज|प्रॉपर्टी|प्लॉट|संपत्ति)/i.test(ql);
  const isCar = /\b(car|auto|vehicle)\b|(गाड़ी|कार|वाहन)/i.test(ql);
  const isCv = /\b(commercial vehicle|cv|truck|bus|taxi)\b|(कमर्शियल)/i.test(ql);
  const isCcOd = /\b(cc|od|overdraft|cash credit|credit card)\b|(क्रेडिट कार्ड|ओवरड्राफ्ट)/i.test(ql);
  const isBt = /\b(balance transfer|bt|top up|topup|transfer)\b|(बैलेंस ट्रांसफर)/i.test(ql);
  const isDocs = /\b(document|documents|doc|paper|papers|kagaz|dastavez)\b|(दस्तावेज़|दस्तावेज|कागज|कागजात)/i.test(ql);
  const isCibil = /\b(cibil|credit score|score|bureau|bounce)\b|(सिबिल|स्कोर|बाउंस)/i.test(ql);
  const isEmi = /\b(emi|interest|rate|roi|byaj|tenure|calculate)\b|(ईएमआई|ब्याज|किस्त)/i.test(ql);
  const isEligibility = /\b(eligib|foir|ltv|salary|income|itr|age)\b|(पात्रता|आयु|इनकम|सैलरी)/i.test(ql);
  const isPartner = /\b(dsa|banker|connector|partner|commission|payout|kyc|code|dhankund)\b|(कोड|कमीशन|पार्टनर|धंकुंड|धनकुंड)/i.test(ql);

  const lines = [];

  if (matchedPolicies.length > 0) {
    const p = matchedPolicies[0];
    if (prefersHindi) {
      lines.push(`**${p.bank_name}** की लाइव पॉलिसी जानकारी (${p.loan_type || 'Loan'}):`);
      lines.push(`• **न्यूनतम CIBIL:** ${p.min_cibil || '700+'}`);
      lines.push(`• **टिकट साइज:** ${p.min_ticket_size || '₹1 Lakh'} से ${p.max_ticket_size || p.max_loan_amount || '₹50 Lakh+'}`);
      if (p.interest_rate) lines.push(`• **ब्याज दर (ROI):** ${p.interest_rate}`);
      if (p.ltv_ratio) lines.push(`• **LTV अनुपात:** ${p.ltv_ratio}`);
      if (p.foir_norms) lines.push(`• **FOIR मानदंड:** ${p.foir_norms}`);
      if (p.tat_days) lines.push(`• **अनुमानित TAT:** ${p.tat_days}`);
    } else {
      lines.push(`**${p.bank_name}** live policy details (${p.loan_type || 'Loan'}):`);
      lines.push(`• **Minimum CIBIL:** ${p.min_cibil || '700+'}`);
      lines.push(`• **Ticket Size:** ${p.min_ticket_size || '₹1 Lakh'} to ${p.max_ticket_size || p.max_loan_amount || '₹50 Lakh+'}`);
      if (p.interest_rate) lines.push(`• **Interest Rate (ROI):** ${p.interest_rate}`);
      if (p.ltv_ratio) lines.push(`• **LTV Ratio:** ${p.ltv_ratio}`);
      if (p.foir_norms) lines.push(`• **FOIR Norms:** ${p.foir_norms}`);
      if (p.tat_days) lines.push(`• **Estimated TAT:** ${p.tat_days}`);
    }
    return lines.join('\n');
  }

  if (isDocs) {
    if (isPersonal) {
      return prefersHindi
        ? '**पर्सनल लोन (Personal Loan) के आवश्यक दस्तावेज़:**\n• KYC: पैन कार्ड, आधार कार्ड एवं पासपोर्ट साइज़ फोटो\n• आय प्रमाण: पिछले ३ माह की सैलरी स्लिप व फॉर्म-16\n• बैंक स्टेटमेंट: पिछले ६ माह का सैलरी अकाउंट स्टेटमेंट (PDF)\n• रोज़गार प्रमाण: कंपनी ID कार्ड / ऑफ़िशियल ईमेल ID / जॉइनिंग लेटर\n• वर्तमान पता प्रमाण: बिजली बिल / रेंट एग्रीमेंट (यदि आधार पता अलग हो)'
        : '**Personal Loan Required Documents:**\n• KYC: PAN Card, Aadhaar Card & Passport Photo\n• Income Proof: Latest 3 months Salary Slips & Form-16\n• Bank Statement: Latest 6 months Salary Account Statement (PDF)\n• Employment Proof: Company ID Card / Official Email / Offer Letter\n• Current Residence Proof: Electricity Bill / Rent Agreement (if different from Aadhaar)';
    }
    if (isBusiness) {
      return prefersHindi
        ? '**बिज़नेस लोन (Business Loan) के आवश्यक दस्तावेज़:**\n• KYC: प्रोप्राइटर/पार्टनर/डायरेक्टर के पैन, आधार व फोटो\n• बिज़नेस प्रमाण: GST रजिस्ट्रेशन / उद्यम (Udyam) / गुमास्ता (कम से कम २–३ वर्ष पुराना)\n• आयकर विवरण: पिछले २–३ वर्षों का ITR, बैलेंस शीट व P&L (CA प्रमाणित)\n• बैंकिंग: पिछले १२ माह का करंट/ओडी अकाउंट बैंक स्टेटमेंट\n• स्वामित्व प्रमाण: घर या बिज़नेस स्थान का मालिकाना प्रमाण (बिजली बिल/रजिस्ट्री)'
        : '**Business Loan Required Documents:**\n• KYC: PAN, Aadhaar & Photo of Proprietor / Partners / Directors\n• Business Vintage Proof: GST Certificate / Udyam Registration / Gumasta (min 2–3 yrs)\n• Financials: Latest 2–3 years ITR with Computation, Balance Sheet & P&L\n• Banking: Latest 12 months Current / CC / OD Bank Statement\n• Ownership Proof: Residence or Office Ownership proof (Electricity Bill / Registry)';
    }
    if (isHome || isLap) {
      return prefersHindi
        ? '**होम लोन / मॉर्गेज लोन (LAP) के आवश्यक दस्तावेज़:**\n• KYC: आवेदक एवं सह-आवेदक के पैन, आधार व फोटो\n• सैलरीड हेतु: ३ माह की सैलरी स्लिप, फॉर्म-16, ६ माह का बैंक स्टेटमेंट\n• स्व-रोज़गार (SENP/SEP) हेतु: २–३ वर्ष का ITR, बैलेंस शीट, GST/उद्यम, १२ माह बैंकिंग\n• प्रॉपर्टी दस्तावेज़: रजिस्ट्री / सेल डीड चेन, डायवर्ज़न, नक्शा पास, प्रॉपर्टी टैक्स रसीद व बिजली बिल\n• यदि लोन ट्रांसफर (BT) है: वर्तमान लोन का सैंक्शन लेटर, LOD (List of Documents) व फोरक्लोज़र लेटर'
        : '**Home Loan / Loan Against Property (LAP) Required Documents:**\n• KYC: PAN, Aadhaar & Photo of Applicant and Co-Applicant(s)\n• Salaried: 3 months Salary Slips, Form-16, 6 months Salary Bank Statement\n• Self-Employed (SENP/SEP): 2–3 years ITR, Balance Sheet/P&L, GST/Udyam, 12 months Banking\n• Property Papers: Complete Chain of Sale Deed/Registry, Diversion, Approved Map, Tax Receipt & Electricity Bill\n• For Balance Transfer: Sanction Letter, LOD (List of Documents) & Foreclosure Letter';
    }
    return prefersHindi
      ? '**सामान्य लोन दस्तावेज़ चेकलिस्ट:**\n• **KYC:** पैन कार्ड, आधार कार्ड, फोटो\n• **सैलरीड:** ३ माह सैलरी स्लिप, फॉर्म-16, ६ माह सैलरी बैंक स्टेटमेंट\n• **बिज़नेस / स्व-रोज़गार:** २–३ वर्ष ITR, GST / उद्यम, १२ माह करंट अकाउंट बैंकिंग\n• **संपत्ति/वाहन लोन:** प्रॉपर्टी चेन दस्तावेज़ या वाहन कोटेशन/RC\n\nआप "My Loan" में किसी भी लोन पर क्लिक करके उसकी पूरी दस्तावेज़ सूची सीधे देख सकते हैं।'
      : '**General Loan Documents Checklist:**\n• **KYC:** PAN Card, Aadhaar Card, Passport Photo\n• **Salaried:** 3 months Salary Slips, Form-16, 6 months Salary Bank Statement\n• **Self-Employed / Business:** 2–3 years ITR, GST/Udyam, 12 months Current Account Banking\n• **Property / Vehicle Loans:** Property Chain Deeds or Vehicle Quotation/RC\n\nTip: Tap any loan inside **My Loan** to view its exact Required Documents Checklist!';
  }

  if (isPersonal) {
    return prefersHindi
      ? '**पर्सनल लोन (Personal Loan) जानकारी:**\n• **राशि:** ₹50,000 से ₹50 लाख तक (प्रोफ़ाइल व सैलरी अनुसार)\n• **ब्याज दर:** सामान्यतः 10.5% – 16% प्रति वर्ष\n• **अवधि:** 12 से 72 माह\n• **न्यूनतम पात्रता:** आयु 21–58 वर्ष, न्यूनतम नेट सैलरी ₹20,000–₹25,000/माह, CIBIL 700+, कम से कम 1 वर्ष का कुल कार्य अनुभव।\n• आवेदन हेतु ऐप के **My Loan → Personal Loan** में जाएँ।'
      : '**Personal Loan Overview:**\n• **Amount:** ₹50,000 to ₹50 Lakh (based on salary & company category)\n• **Interest Rate:** Typically 10.5% – 16% p.a.\n• **Tenure:** 12 to 72 months\n• **Eligibility:** Age 21–58 yrs, min net salary ₹20,000–₹25,000/mo, CIBIL 700+, min 1 year total work experience.\n• Apply directly from **My Loan → Personal Loan**.';
  }

  if (isHome) {
    return prefersHindi
      ? '**होम लोन (Home Loan) जानकारी:**\n• **LTV (लोन अनुपात):** ₹30 लाख तक 90% तक, ₹30L–₹75L पर 80%, ₹75L+ पर 75% (बैंक पॉलिसी अनुसार)\n• **अवधि:** 30 वर्ष तक\n• **पात्रता:** सैलरीड तथा स्व-रोज़गार (ITR, बैंकिंग सरोगेट, असेस्ड इनकम प्रोग्राम उपलब्ध)\n• **CIBIL:** 700+ (अफ़ोर्डेबल हाउसिंग में 650+ या NTC भी संभव)\n• आवेदन हेतु **My Loan → Home Loan** चुनें।'
      : '**Home Loan Overview:**\n• **LTV Ratio:** Up to 90% (≤₹30L), 80% (₹30L–₹75L), 75% (>₹75L) as per bank policy\n• **Tenure:** Up to 30 years\n• **Income Programs:** Salaried, ITR-based SENP/SEP, Banking Surrogate, GST & Assessed Income programs\n• **CIBIL:** 700+ for Prime banks (650+ / NTC possible in Affordable HFCs)\n• Apply via **My Loan → Home Loan**.';
  }

  if (isLap) {
    return prefersHindi
      ? '**मॉर्गेज लोन / लोन अगेंस्ट प्रॉपर्टी (LAP):**\n• **LTV:** रिहायशी/कमर्शियल प्रॉपर्टी के बाज़ार मूल्य का 60%–75% तक\n• **अवधि:** 15 से 20 वर्ष तक\n• **प्रॉपर्टी प्रकार:** रजिस्ट्री/डायवर्टेड रिहायशी, कमर्शियल, इंडस्ट्रियल व चुनिंदा बैंकों में ग्राम पंचायत/प्लॉट फ़ंडिंग भी उपलब्ध।\n• **इनकम प्रोग्राम:** ITR, बैंकिंग (ABB), GST टर्नओवर, रेंटल इनकम व लिप/असेस्ड इनकम।\n• आवेदन हेतु **My Loan → Mortgage Loan** चुनें।'
      : '**Mortgage Loan / Loan Against Property (LAP):**\n• **LTV:** Typically 60%–75% of property market value\n• **Tenure:** Up to 15–20 years\n• **Eligible Properties:** Residential, Commercial, Industrial, and Plot/Gram Panchayat funding in select partner banks\n• **Income Programs:** ITR, Banking ABB Surrogate, GST Turnover, Rental Income & Assessed Income\n• Apply via **My Loan → Mortgage Loan**.';
  }

  if (isBusiness) {
    return prefersHindi
      ? '**बिज़नेस लोन (Business Loan — अनसिक्योर्ड):**\n• **राशि:** ₹1 लाख से ₹75 लाख तक\n• **विंटेज:** कम से कम 2–3 वर्ष का बिज़नेस प्रमाण (GST / उद्यम / गुमास्ता)\n• **पात्रता:** CIBIL 700+, पिछले 6–12 माह में न्यूनतम या शून्य EMI बाउंस, और घर या ऑफिस में से कम से कम एक स्वामित्व (Owned) होना सामान्यतः आवश्यक।\n• **अवधि:** 12 से 48 माह।\n• आवेदन हेतु **My Loan → Business Loan** चुनें।'
      : '**Unsecured Business Loan Overview:**\n• **Amount:** ₹1 Lakh to ₹75 Lakh\n• **Business Vintage:** Minimum 2–3 years proof (GST / Udyam / Gumasta)\n• **Key Norms:** CIBIL 700+, clean 6–12 months banking with minimal bounces, and at least one owned property (Residence or Business) for most banks.\n• **Tenure:** 12 to 48 months.\n• Apply via **My Loan → Business Loan**.';
  }

  if (isCar || isCv) {
    return prefersHindi
      ? '**कार लोन / कमर्शियल व्हीकल (CV) लोन:**\n• नई और पुरानी (Used) कार तथा कमर्शियल वाहन (ट्रक, पिकअप, टैक्सी, बस) हेतु 85%–100% ऑन-रोड फ़ंडिंग उपलब्ध।\n• **दस्तावेज़:** KYC (पैन/आधार), ६ माह बैंक स्टेटमेंट, आय प्रमाण/ITR, डीलर कोटेशन या RC व इंश्योरेंस कॉपी।\n• आवेदन हेतु **My Loan → Car Loan / Commercial Vehicle** चुनें।'
      : '**Car Loan & Commercial Vehicle (CV) Loan:**\n• Up to 85%–100% funding on New & Used Cars and Commercial Vehicles (Trucks, Pickups, Taxis, Buses).\n• **Documents:** KYC (PAN/Aadhaar), 6 months Banking, Income proof/ITR, Dealer Quotation or RC & Insurance.\n• Apply via **My Loan → Car Loan / Commercial Vehicle**.';
  }

  if (isCcOd || isBt) {
    return prefersHindi
      ? '**CC/OD लिमिट, क्रेडिट कार्ड एवं लोन बैलेंस ट्रांसफर (BT):**\n• **लोन ट्रांसफर (BT + Top-Up):** उच्च ब्याज दर वाले मौजूदा होम/मॉर्गेज/पर्सनल लोन को कम ब्याज दर वाले बैंक में ट्रांसफर कर अतिरिक्त टॉप-अप राशि प्राप्त करें।\n• **CC/OD लिमिट:** बिज़नेस वर्किंग कैपिटल हेतु प्रॉपर्टी या स्टॉक पर कैश क्रेडिट / ओवरड्राफ्ट सुविधा (केवल उपयोग की गई राशि पर ब्याज)।\n• **क्रेडिट कार्ड:** सैलरीड व स्व-रोज़गार दोनों के लिए प्रमुख बैंकों के कार्ड।'
      : '**CC/OD Limit, Credit Card & Loan Balance Transfer (BT):**\n• **Balance Transfer + Top-Up:** Shift high-interest Home/LAP/Personal loans to a lower ROI bank and avail extra top-up funds.\n• **CC/OD Limit:** Working capital facility where interest is charged only on the utilized amount.\n• **Credit Cards:** Leading bank cards for salaried & self-employed applicants.';
  }

  if (isCibil || isEligibility) {
    return prefersHindi
      ? '**CIBIL स्कोर एवं लोन पात्रता (FOIR / LTV) गाइड:**\n• **750+ CIBIL:** सर्वश्रेष्ठ ब्याज दर और तेज़ स्वीकृति।\n• **700–749 CIBIL:** अधिकांश प्राइम बैंकों व NBFCs में स्वीकृत।\n• **650–699 / -1 (NTC):** अफ़ोर्डेबल हाउसिंग फ़ाइनेंस व चुनिंदा NBFCs में संभव।\n• **FOIR (आय अनुपात):** सैलरी/इनकम के अनुसार 55% से 75% तक कुल EMI क्षमता।\n• **टिप:** समय पर EMI भरें, क्रेडिट कार्ड उपयोग 30% से कम रखें और बार-बार लोन इन्क्वायरी न करें।'
      : '**CIBIL Score & Loan Eligibility (FOIR / LTV) Guide:**\n• **750+ CIBIL:** Best interest rates & fastest approval.\n• **700–749 CIBIL:** Accepted by most Prime banks & NBFCs.\n• **650–699 / -1 (NTC):** Eligible with Affordable HFCs & select NBFCs.\n• **FOIR Norms:** Typically 55%–75% of net income depending on income slab.\n• **Tips:** Pay EMIs on time, keep credit card utilization below 30%, and avoid multiple simultaneous hard inquiries.';
  }

  if (isEmi) {
    return prefersHindi
      ? '**EMI एवं ब्याज गणना (EMI Calculator):**\nEMI का सूत्र: `[P × R × (1+R)^N] / [(1+R)^N − 1]`\nउदाहरण: ₹10 लाख लोन पर 9% वार्षिक ब्याज (20 वर्ष) के लिए मासिक EMI लगभग **₹8,997** होती है।\nसटीक गणना हेतु ऐप में **My Loan → EMI Calculator** का उपयोग करें।'
      : '**EMI & Interest Guide:**\nFormula: `[P × R × (1+R)^N] / [(1+R)^N − 1]`\nExample: For ₹10 Lakh at 9% p.a. for 20 years, monthly EMI is approx **₹8,997**.\nUse the built-in **EMI Calculator** on the **My Loan** screen for instant calculations!';
  }

  if (isPartner) {
    const codeCount = bankCodes.length;
    return prefersHindi
      ? `**Dhankund Partner / DSA / Banker सहायता:**\n• **रेफरल व कमीशन:** "My Referral" से लीड रेफर करें और डिस्बर्समेंट पर आकर्षक पेआउट सीधे बैंक खाते में पाएँ।\n• **KYC व बैंक लिंकिंग:** पेआउट सक्रिय करने हेतु **My Profile** में पैन/आधार KYC और बैंक अकाउंट पूरा करें।\n• **बैंक/NBFC कोड लिस्ट:** ${codeCount > 0 ? `वर्तमान में ${codeCount} सक्रिय बैंक/NBFC कोड उपलब्ध हैं` : 'सभी बैंक/NBFC कोड'} — इन्हें **My Profile → Code List** में देखें।\n• **संपर्क:** 9669084666 | info@dhankund.com`
      : `**Dhankund Partner / DSA / Banker Support:**\n• **Referrals & Payouts:** Refer loan leads from **My Referral** and earn payouts directly to your linked bank account.\n• **KYC & Bank Linking:** Complete KYC & Bank details in **My Profile** to activate payouts.\n• **Bank/NBFC Code List:** ${codeCount > 0 ? `${codeCount} active bank/NBFC codes are available` : 'All active bank/NBFC codes'} under **My Profile → Code List**.\n• **Support:** 9669084666 | info@dhankund.com`;
  }

  return prefersHindi
    ? `नमस्ते! मैं **Dhankund AI Loan Assistant** हूँ।\nआप मुझसे लोन से जुड़ा कोई भी प्रश्न पूछ सकते हैं, जैसे:\n• **पर्सनल / बिज़नेस / होम / मॉर्गेज / कार लोन** की पात्रता व ब्याज दर\n• किसी भी लोन के लिए **आवश्यक दस्तावेज़ (Documents)**\n• **CIBIL स्कोर**, **FOIR**, **LTV** और **EMI** जानकारी\n• किसी विशेष बैंक (जैसे HDFC, ICICI, SBI, Axis आदि) की पॉलिसी\n• **Dhankund DSA / Banker / Connector** कोड और पेआउट सहायता\n\nसीधे सहायता हेतु कॉल करें: **9669084666** या ईमेल करें: **info@dhankund.com**।`
    : `Hello! I am **Dhankund AI Loan Assistant**.\nAsk me anything about loans, such as:\n• **Personal, Business, Home, Mortgage (LAP), Car & CV Loan** eligibility & rates\n• **Required Documents** for any loan category\n• **CIBIL Score**, **FOIR**, **LTV**, and **EMI** guidance\n• Specific **Bank Policies** (e.g., HDFC, ICICI, SBI, Axis)\n• **Dhankund DSA / Banker / Connector** codes, KYC & payout help\n\nFor direct assistance call **9669084666** or email **info@dhankund.com**.`;
}

const CREATIVE_PALETTES = {
  corporate_gold: { colorHex: '0xFF093A7A', accentHex: '0xFFD4AF37', visualTone: 'luxury corporate navy blue and metallic gold fintech style' },
  festive_offer: { colorHex: '0xFFD63031', accentHex: '0xFFFFB703', visualTone: 'vibrant festive Indian celebration lighting warm gold and crimson style' },
  emerald_growth: { colorHex: '0xFF27AE60', accentHex: '0xFF093A7A', visualTone: 'fresh modern emerald green and clean white financial prosperity style' },
  royal_purple: { colorHex: '0xFF6C5CE7', accentHex: '0xFFFFD166', visualTone: 'sleek contemporary royal purple and indigo digital banking gradient style' },
};

function sanitizeColorHex(raw, fallback) {
  const s = String(raw || '').trim();
  if (/^0xFF[0-9A-Fa-f]{6}$/.test(s)) return s;
  if (/^#[0-9A-Fa-f]{6}$/.test(s)) return '0xFF' + s.slice(1).toUpperCase();
  return fallback || '0xFF093A7A';
}

export function buildFallbackCreativePlan(rawPrompt, options = {}) {
  const prompt = String(rawPrompt || '').trim();
  const lang = String(options.lang || 'en').trim().toLowerCase();
  const styleKey = CREATIVE_PALETTES[options.style] ? options.style : 'corporate_gold';
  const palette = CREATIVE_PALETTES[styleKey];
  const isHindi = lang === 'hi' || /[\u0900-\u097F]/.test(prompt);

  const cleanTopic = prompt.replace(/\s+/g, ' ').slice(0, 80);
  const ql = prompt.toLowerCase();
  let productLabel = isHindi ? 'तुरंत लोन ऑफर' : 'Instant Loan Offer';
  let highlight = isHindi ? 'कम ब्याज दर • त्वरित स्वीकृति • 50+ बैंक व NBFC' : 'Lowest Interest Rates • Fast Approval • 50+ Banks & NBFCs';
  if (/home|housing|flat|ghar|होम|गृह/i.test(ql)) {
    productLabel = isHindi ? 'होम लोन स्पेशल ऑफर' : 'Special Home Loan Offer';
    highlight = isHindi ? 'सपनों का घर अब आसान किस्तों और तेज़ स्वीकृति के साथ' : 'Own your dream home with low EMIs & fast doorstep approval';
  } else if (/business|msme|vyapar|बिजनेस|बिज़नेस|व्यापार/i.test(ql)) {
    productLabel = isHindi ? 'बिज़नेस लोन ग्रोथ ऑफर' : 'Business Loan Growth Offer';
    highlight = isHindi ? 'बिना गारंटी ₹75 लाख तक — अपने व्यापार को दें नई उड़ान' : 'Up to ₹75 Lakh unsecured funding to scale your business fast';
  } else if (/mortgage|lap|property|मॉर्गेज|प्रॉपर्टी/i.test(ql)) {
    productLabel = isHindi ? 'मॉर्गेज लोन (LAP) ऑफर' : 'Mortgage Loan (LAP) Offer';
    highlight = isHindi ? 'प्रॉपर्टी पर अधिकतम लोन राशि और आकर्षक ब्याज दर' : 'Unlock maximum property value with flexible 15–20 year tenure';
  } else if (/personal|salaried|पर्सनल/i.test(ql)) {
    productLabel = isHindi ? 'इंस्टेंट पर्सनल लोन ऑफर' : 'Instant Personal Loan Offer';
    highlight = isHindi ? 'न्यूनतम दस्तावेज़ों में तेज़ प्रोसेसिंग और सीधी बैंक ट्रांसफर' : 'Minimal documentation, rapid approval & direct bank disbursal';
  } else if (/car|vehicle|commercial|कार|वाहन|कमर्शियल/i.test(ql)) {
    productLabel = isHindi ? 'कार एवं कमर्शियल व्हीकल लोन' : 'Car & Commercial Vehicle Loan';
    highlight = isHindi ? 'नई और पुरानी गाड़ियों पर आसान फाइनेंस और तेज़ मंजूरी' : 'Fast financing on new & used cars and commercial vehicles';
  } else if (/credit card|क्रेडिट कार्ड/i.test(ql)) {
    productLabel = isHindi ? 'प्रीमियम क्रेडिट कार्ड ऑफर' : 'Premium Credit Card Offer';
    highlight = isHindi ? 'प्रमुख बैंकों के बेस्ट रिवॉर्ड और कैशबैक कार्ड्स' : 'Top bank credit cards with cashback, rewards & quick approval';
  } else if (/dsa|partner|banker|referral|पार्टनर|कमीशन/i.test(ql)) {
    productLabel = isHindi ? 'धनकुंड DSA पार्टनर प्रोग्राम' : 'Dhankund DSA Partner Program';
    highlight = isHindi ? 'लीड रेफर करें और हर डिस्बर्समेंट पर शानदार पेआउट पाएँ' : 'Refer loan leads & earn high slab payouts on every disbursal';
  }

  const title = cleanTopic.length > 0 && cleanTopic.length <= 44
    ? cleanTopic
    : productLabel;
  const subtitle = cleanTopic.length > 44
    ? cleanTopic.slice(0, 96)
    : highlight;
  const cta = isHindi ? 'अभी आवेदन करें • 9669084666' : 'Apply Now on Dhankund App • 9669084666';

  const baseArtPrompt = `Clean high-resolution commercial fintech mobile app banner background artwork about "${prompt}", ${palette.visualTone}, cinematic lighting, ultra sharp, no text, no watermark, wide composition`;

  return {
    title: title,
    subtitle: subtitle,
    cta: cta,
    color_hex: palette.colorHex,
    accent_hex: palette.accentHex,
    banner_image_prompt: baseArtPrompt,
    scenes: [
      {
        headline: title,
        subtext: isHindi ? 'धनकुंड ग्लोबल प्राइवेट लिमिटेड प्रस्तुत करता है' : 'Dhankund Global Private Limited Presents',
        image_prompt: `${baseArtPrompt}, dramatic hero opening shot`,
      },
      {
        headline: isHindi ? 'तेज़ स्वीकृति • न्यूनतम ब्याज दर' : 'Fast Approval • Lowest ROI',
        subtext: subtitle,
        image_prompt: `${baseArtPrompt}, happy Indian professionals and modern banking growth theme`,
      },
      {
        headline: cta,
        subtext: 'www.dhankund.com • 50+ Partner Banks & NBFCs',
        image_prompt: `${baseArtPrompt}, triumphant financial success skyline sunset theme`,
      },
    ],
  };
}

async function decodeWorkersAiImageBytes(aiOutput) {
  if (!aiOutput) return null;
  if (aiOutput instanceof Uint8Array) return aiOutput;
  if (aiOutput instanceof ArrayBuffer) return new Uint8Array(aiOutput);
  if (typeof aiOutput === 'string' && aiOutput.trim()) {
    const clean = aiOutput.replace(/^data:image\/[a-zA-Z0-9.+-]+;base64,/, '').trim();
    const bin = atob(clean);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i += 1) out[i] = bin.charCodeAt(i);
    return out;
  }
  if (typeof aiOutput === 'object') {
    if (typeof aiOutput.image === 'string' && aiOutput.image.trim()) {
      return decodeWorkersAiImageBytes(aiOutput.image);
    }
    if (aiOutput.result && typeof aiOutput.result.image === 'string') {
      return decodeWorkersAiImageBytes(aiOutput.result.image);
    }
    if (typeof aiOutput.getReader === 'function') {
      const reader = aiOutput.getReader();
      const chunks = [];
      let total = 0;
      while (true) {
        const part = await reader.read();
        if (part.done) break;
        if (part.value) {
          const u8 = part.value instanceof Uint8Array ? part.value : new Uint8Array(part.value);
          chunks.push(u8);
          total += u8.byteLength;
        }
      }
      const merged = new Uint8Array(total);
      let offset = 0;
      for (const ch of chunks) {
        merged.set(ch, offset);
        offset += ch.byteLength;
      }
      return total > 0 ? merged : null;
    }
  }
  return null;
}

function detectImageMeta(bytes) {
  if (bytes && bytes.length >= 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
    return { ext: 'png', contentType: 'image/png' };
  }
  return { ext: 'jpg', contentType: 'image/jpeg' };
}

async function generateAndStoreAiImage(env, promptText, keyPrefix) {
  if (!env || !env.AI || typeof env.AI.run !== 'function' || !env.R2_BUCKET) return null;
  const safePrompt = String(promptText || '').trim().slice(0, 600);
  if (!safePrompt) return null;

  let rawOutput = null;
  try {
    rawOutput = await env.AI.run('@cf/black-forest-labs/flux-1-schnell', {
      prompt: safePrompt,
      steps: 4,
    });
  } catch (fluxErr) {
    console.error('FLUX image generation fallback to SDXL:', fluxErr && fluxErr.message ? fluxErr.message : fluxErr);
    try {
      rawOutput = await env.AI.run('@cf/stabilityai/stable-diffusion-xl-base-1.0', {
        prompt: safePrompt,
        num_steps: 12,
      });
    } catch (sdxlErr) {
      console.error('SDXL image generation failed:', sdxlErr && sdxlErr.message ? sdxlErr.message : sdxlErr);
      return null;
    }
  }

  const bytes = await decodeWorkersAiImageBytes(rawOutput);
  if (!bytes || bytes.byteLength < 64) return null;
  const meta = detectImageMeta(bytes);
  const r2Key = `${keyPrefix}.${meta.ext}`;
  await env.R2_BUCKET.put(r2Key, bytes, {
    httpMetadata: { contentType: meta.contentType },
  });
  return '/api/v1/download/' + encodeURIComponent(r2Key);
}

export function registerAppFeatureRoutes(app, deps) {
  const { auth, requireAdmin, readJson } = deps;

  // ---------- 1. Bank & NBFC Code List (CRM <-> Mobile App) ----------
  app.get('/api/v1/bank-codes', auth, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const rows = await all(
      c.env,
      'SELECT * FROM bank_codes WHERE is_active = 1 ORDER BY display_order ASC, lower(bank_name) ASC'
    );
    return c.json((rows || []).map((r) => Object.assign({}, r, { is_active: r.is_active === 1 })));
  });

  app.get('/api/v1/admin/bank-codes', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const rows = await all(
      c.env,
      'SELECT * FROM bank_codes ORDER BY display_order ASC, lower(bank_name) ASC, created_at DESC'
    );
    return c.json((rows || []).map((r) => Object.assign({}, r, { is_active: r.is_active === 1 })));
  });

  app.post('/api/v1/admin/bank-codes', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const b = await readJson(c);
    const bankName = String(b.bank_name || '').trim();
    const code = String(b.code || '').trim();
    if (!bankName || !code) {
      return c.json({ error: 'bank_name and code are required' }, 400);
    }
    const now = nowIso();
    const id = randomId();
    await insertRow(c.env, 'bank_codes', {
      id,
      bank_name: bankName,
      code,
      product_type: String(b.product_type || '').trim() || null,
      branch_city: String(b.branch_city || '').trim() || null,
      rm_name: String(b.rm_name || '').trim() || null,
      rm_mobile: String(b.rm_mobile || '').trim() || null,
      remarks: String(b.remarks || '').trim() || null,
      is_active: b.is_active === false ? 0 : 1,
      display_order: Number(b.display_order) || 0,
      created_at: now,
      updated_at: now,
    });
    const fresh = await first(c.env, 'SELECT * FROM bank_codes WHERE id = ?', [id]);
    return c.json({ success: true, id, item: fresh ? Object.assign({}, fresh, { is_active: fresh.is_active === 1 }) : null });
  });

  app.put('/api/v1/admin/bank-codes/:id', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const id = c.req.param('id');
    const b = await readJson(c);
    const bankName = String(b.bank_name || '').trim();
    const code = String(b.code || '').trim();
    if (!bankName || !code) {
      return c.json({ error: 'bank_name and code are required' }, 400);
    }
    await updateRow(c.env, 'bank_codes', 'id', id, {
      bank_name: bankName,
      code,
      product_type: String(b.product_type || '').trim() || null,
      branch_city: String(b.branch_city || '').trim() || null,
      rm_name: String(b.rm_name || '').trim() || null,
      rm_mobile: String(b.rm_mobile || '').trim() || null,
      remarks: String(b.remarks || '').trim() || null,
      is_active: b.is_active === false ? 0 : 1,
      display_order: Number(b.display_order) || 0,
      updated_at: nowIso(),
    });
    return c.json({ success: true });
  });

  app.delete('/api/v1/admin/bank-codes/:id', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    await run(c.env, 'DELETE FROM bank_codes WHERE id = ?', [c.req.param('id')]);
    return c.json({ success: true });
  });

  // ---------- 2. Home Promo Video below App Banner (CRM <-> Mobile App) ----------
  app.get('/api/v1/promo-video', async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const row = await first(
      c.env,
      'SELECT * FROM app_promo_videos WHERE is_active = 1 ORDER BY updated_at DESC, created_at DESC LIMIT 1'
    );
    return c.json({
      video: row ? Object.assign({}, row, { is_active: row.is_active === 1 }) : null,
    });
  });

  app.get('/api/v1/admin/promo-videos', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const rows = await all(c.env, 'SELECT * FROM app_promo_videos ORDER BY updated_at DESC, created_at DESC');
    return c.json((rows || []).map((r) => Object.assign({}, r, { is_active: r.is_active === 1 })));
  });

  app.post('/api/v1/admin/promo-videos', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const b = await readJson(c);
    const videoUrl = String(b.video_url || '').trim();
    if (!videoUrl) return c.json({ error: 'video_url is required' }, 400);
    const isActive = b.is_active === false ? 0 : 1;
    const now = nowIso();
    const id = randomId();
    if (isActive === 1) {
      await run(c.env, 'UPDATE app_promo_videos SET is_active = 0, updated_at = ? WHERE is_active = 1', [now]);
    }
    await insertRow(c.env, 'app_promo_videos', {
      id,
      title: String(b.title || '').trim() || 'Featured Video',
      subtitle: String(b.subtitle || '').trim() || null,
      video_url: videoUrl,
      is_active: isActive,
      created_at: now,
      updated_at: now,
    });
    const fresh = await first(c.env, 'SELECT * FROM app_promo_videos WHERE id = ?', [id]);
    return c.json({ success: true, id, video: fresh ? Object.assign({}, fresh, { is_active: fresh.is_active === 1 }) : null });
  });

  app.patch('/api/v1/admin/promo-videos/:id', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const id = c.req.param('id');
    const b = await readJson(c);
    const now = nowIso();
    const patch = { updated_at: now };
    if (b.title !== undefined) patch.title = String(b.title || '').trim();
    if (b.subtitle !== undefined) patch.subtitle = String(b.subtitle || '').trim() || null;
    if (b.is_active !== undefined) {
      const nextActive = b.is_active ? 1 : 0;
      if (nextActive === 1) {
        await run(c.env, 'UPDATE app_promo_videos SET is_active = 0, updated_at = ? WHERE id != ?', [now, id]);
      }
      patch.is_active = nextActive;
    }
    await updateRow(c.env, 'app_promo_videos', 'id', id, patch);
    return c.json({ success: true });
  });

  app.delete('/api/v1/admin/promo-videos/:id', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    await run(c.env, 'DELETE FROM app_promo_videos WHERE id = ?', [c.req.param('id')]);
    return c.json({ success: true });
  });

  // ---------- 3. Dhankund AI Loan Assistant (Cloudflare Workers Native) ----------
  app.post('/api/v1/ai/loan-chat', auth, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const b = await readJson(c);
    const message = String(b.message || '').trim();
    const lang = String(b.lang || 'en').trim().toLowerCase();
    if (!message) return c.json({ error: 'message is required' }, 400);

    const [policies, bankCodes] = await Promise.all([
      all(c.env, "SELECT bank_name, loan_type, min_cibil, min_ticket_size, max_ticket_size, max_loan_amount, interest_rate, ltv_ratio, foir_norms, tat_days FROM bank_policies WHERE status = 'approved' OR status IS NULL LIMIT 40").catch(() => []),
      all(c.env, 'SELECT bank_name, code, product_type FROM bank_codes WHERE is_active = 1 LIMIT 40').catch(() => []),
    ]);

    // If Cloudflare Workers AI binding (`env.AI`) is available, use it grounded on live D1 data
    if (c.env && c.env.AI && typeof c.env.AI.run === 'function') {
      try {
        const policyBrief = (policies || []).slice(0, 15)
          .map((p) => `${p.bank_name} (${p.loan_type || 'Loan'}): CIBIL ${p.min_cibil || '700+'}, Ticket ${p.min_ticket_size || ''}-${p.max_ticket_size || p.max_loan_amount || ''}, ROI ${p.interest_rate || 'standard'}`)
          .join('\n');
        const systemPrompt =
          'You are Dhankund AI Loan Assistant for Dhankund Global Private Limited (Indore, Helpline: 9669084666, Email: info@dhankund.com). ' +
          'Answer loan questions accurately, concisely, and helpfully in ' + (lang === 'hi' ? 'Hindi (Devanagari)' : 'the user language (Hindi or English)') + '. ' +
          'Never invent guaranteed approval promises. Live partner bank policies:\n' + policyBrief;
        const aiRes = await c.env.AI.run('@cf/meta/llama-3.1-8b-instruct', {
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: message.slice(0, 800) },
          ],
          max_tokens: 420,
        });
        const aiText = (aiRes && (aiRes.response || (aiRes.result && aiRes.result.response))) ? String(aiRes.response || aiRes.result.response).trim() : '';
        if (aiText) {
          return c.json({ reply: aiText, engine: 'cloudflare-workers-ai' });
        }
      } catch (err) {
        console.error('Workers AI fallback to grounded loan engine:', err && err.message ? err.message : err);
      }
    }

    const reply = buildGroundedLoanReply(message, { lang, policies, bankCodes });
    return c.json({ reply, engine: 'dhankund-grounded-edge' });
  });

  // ---------- 4. AI Mobile App Banner & Promo Video Creative Studio (Cloudflare Workers AI + R2) ----------
  app.post('/api/v1/admin/ai/generate-creative', requireAdmin, async function (c) {
    await ensureAppFeaturesSchema(c.env);
    const b = await readJson(c);
    const prompt = String(b.prompt || '').trim();
    const lang = String(b.lang || b.language || 'en').trim().toLowerCase();
    const style = String(b.style || 'corporate_gold').trim().toLowerCase();
    const generateBanner = b.generate_banner !== false;
    const generateVideo = b.generate_video !== false;

    if (prompt.length < 3) {
      return c.json({ error: 'Please enter a descriptive prompt (at least 3 characters).' }, 400);
    }

    const fallbackPlan = buildFallbackCreativePlan(prompt, { lang, style });
    let plan = fallbackPlan;
    let textEngine = 'dhankund-creative-edge';
    let imageEngine = 'branded-canvas';

    // Step 1: Enhance copy & 3-scene storyboard via Cloudflare Workers AI LLM if available
    if (c.env && c.env.AI && typeof c.env.AI.run === 'function') {
      try {
        const llmSystem =
          'You are a creative marketing director for Dhankund Global Private Limited (Indian loan & DSA fintech company, helpline 9669084666, website www.dhankund.com). ' +
          'Return ONLY valid minified JSON with keys: title (<=48 chars), subtitle (<=95 chars), cta (<=48 chars), color_hex (format 0xFFRRGGBB), banner_image_prompt (detailed English text-to-image prompt with NO text inside the image), ' +
          'and scenes (array of exactly 3 objects, each with headline <=42 chars, subtext <=85 chars, image_prompt in English with NO text in image). ' +
          'Write title, subtitle, cta, headline and subtext in ' + (lang === 'hi' ? 'Hindi (Devanagari)' : 'clear Indian English') + '.';
        const aiTextRes = await c.env.AI.run('@cf/meta/llama-3.1-8b-instruct', {
          messages: [
            { role: 'system', content: llmSystem },
            { role: 'user', content: `Campaign prompt: ${prompt.slice(0, 500)}\nVisual style: ${style}` },
          ],
          max_tokens: 650,
        });
        const rawStr = (aiTextRes && (aiTextRes.response || (aiTextRes.result && aiTextRes.result.response)))
          ? String(aiTextRes.response || aiTextRes.result.response).trim()
          : '';
        const jsonMatch = rawStr.match(/\{[\s\S]*\}/);
        if (jsonMatch) {
          const parsed = JSON.parse(jsonMatch[0]);
          if (parsed && typeof parsed === 'object') {
            const parsedScenes = Array.isArray(parsed.scenes) && parsed.scenes.length >= 3
              ? parsed.scenes.slice(0, 3).map((s, idx) => ({
                  headline: String((s && s.headline) || fallbackPlan.scenes[idx].headline).trim().slice(0, 64),
                  subtext: String((s && s.subtext) || fallbackPlan.scenes[idx].subtext).trim().slice(0, 120),
                  image_prompt: String((s && s.image_prompt) || fallbackPlan.scenes[idx].image_prompt).trim().slice(0, 500),
                }))
              : fallbackPlan.scenes;
            plan = {
              title: String(parsed.title || fallbackPlan.title).trim().slice(0, 64),
              subtitle: String(parsed.subtitle || fallbackPlan.subtitle).trim().slice(0, 140),
              cta: String(parsed.cta || fallbackPlan.cta).trim().slice(0, 64),
              color_hex: sanitizeColorHex(parsed.color_hex, fallbackPlan.color_hex),
              accent_hex: fallbackPlan.accent_hex,
              banner_image_prompt: String(parsed.banner_image_prompt || fallbackPlan.banner_image_prompt).trim().slice(0, 500),
              scenes: parsedScenes,
            };
            textEngine = 'cloudflare-workers-ai';
          }
        }
      } catch (err) {
        console.error('AI creative copy fallback:', err && err.message ? err.message : err);
      }
    }

    // Step 2: Generate AI artwork via Cloudflare Workers AI (FLUX / SDXL) and store in R2
    const stamp = `${Date.now()}_${randomId().slice(0, 6)}`;
    let bannerImageUrl = null;
    const sceneImageUrls = [null, null, null];

    if (c.env && c.env.AI && typeof c.env.AI.run === 'function' && c.env.R2_BUCKET) {
      const jobs = [];
      if (generateBanner) {
        jobs.push(
          generateAndStoreAiImage(c.env, plan.banner_image_prompt, `banners/ai_${stamp}_banner`)
            .then((url) => { bannerImageUrl = url; })
            .catch(() => null)
        );
      }
      if (generateVideo) {
        for (let i = 0; i < plan.scenes.length; i += 1) {
          jobs.push(
            generateAndStoreAiImage(c.env, plan.scenes[i].image_prompt, `banners/ai_${stamp}_scene_${i + 1}`)
              .then((url) => { sceneImageUrls[i] = url; })
              .catch(() => null)
          );
        }
      }
      await Promise.all(jobs);
      if (bannerImageUrl || sceneImageUrls.some(Boolean)) {
        imageEngine = 'cloudflare-workers-ai-flux';
      }
    }

    const finalScenes = plan.scenes.map((scene, idx) => ({
      index: idx + 1,
      headline: scene.headline,
      subtext: scene.subtext,
      image_url: sceneImageUrls[idx] || bannerImageUrl || null,
    }));

    return c.json({
      success: true,
      engine: `${textEngine}+${imageEngine}`,
      prompt: prompt,
      banner: {
        title: plan.title,
        subtitle: plan.subtitle,
        cta: plan.cta,
        color_hex: plan.color_hex,
        accent_hex: plan.accent_hex,
        image_url: bannerImageUrl || finalScenes[0]?.image_url || null,
      },
      video: {
        title: plan.title,
        subtitle: plan.subtitle,
        cta: plan.cta,
        color_hex: plan.color_hex,
        accent_hex: plan.accent_hex,
        duration_seconds: 9,
        scenes: finalScenes,
      },
    });
  });
}
