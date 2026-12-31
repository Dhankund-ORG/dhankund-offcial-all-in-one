// Zero-dependency Excel (.xlsx), XML SpreadsheetML (.xls), CSV, and TSV parser
// for Cloudflare Workers (and Node.js 20+ tests) using Web DecompressionStream.

const textDecoder = new TextDecoder('utf-8', { fatal: false });

export function decodeXmlEntities(str) {
  if (!str) return '';
  return String(str)
    .replace(/&#x([0-9a-fA-F]+);/g, function (_, hex) {
      const cp = parseInt(hex, 16);
      return Number.isFinite(cp) ? String.fromCodePoint(cp) : '';
    })
    .replace(/&#(\d+);/g, function (_, dec) {
      const cp = parseInt(dec, 10);
      return Number.isFinite(cp) ? String.fromCodePoint(cp) : '';
    })
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&');
}

function readU16(bytes, offset) {
  return bytes[offset] | (bytes[offset + 1] << 8);
}

function readU32(bytes, offset) {
  return (
    (bytes[offset]) |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24)
  ) >>> 0;
}

async function inflateRaw(slice) {
  if (typeof DecompressionStream === 'undefined') {
    throw new Error('DecompressionStream is unavailable in this runtime');
  }
  const ds = new DecompressionStream('deflate-raw');
  const writer = ds.writable.getWriter();
  const writePromise = writer.write(slice).then(function () { return writer.close(); });
  const reader = ds.readable.getReader();
  const chunks = [];
  while (true) {
    const res = await reader.read();
    if (res.done) break;
    if (res.value) chunks.push(res.value);
  }
  await writePromise.catch(function () {});
  const total = chunks.reduce(function (acc, ch) { return acc + ch.length; }, 0);
  const out = new Uint8Array(total);
  let pos = 0;
  for (const ch of chunks) {
    out.set(ch, pos);
    pos += ch.length;
  }
  return out;
}

// Reads ZIP entries via the End-of-Central-Directory record so .xlsx files
// written with streaming data descriptors (compSize = 0 in local headers)
// are always unpacked accurately.
export async function extractZipEntries(uint8, targetFilter) {
  const entries = new Map();
  if (!uint8 || uint8.length < 22) return entries;

  // Locate End of Central Directory (PK\x05\x06) scanning backwards up to 64KB + 22
  const minPos = Math.max(0, uint8.length - 65557);
  let eocdOffset = -1;
  for (let i = uint8.length - 22; i >= minPos; i--) {
    if (
      uint8[i] === 0x50 &&
      uint8[i + 1] === 0x4b &&
      uint8[i + 2] === 0x05 &&
      uint8[i + 3] === 0x06
    ) {
      eocdOffset = i;
      break;
    }
  }

  if (eocdOffset >= 0) {
    const totalEntries = readU16(uint8, eocdOffset + 10);
    const cdSize = readU32(uint8, eocdOffset + 12);
    const cdOffset = readU32(uint8, eocdOffset + 16);
    let pos = cdOffset;
    const cdEnd = Math.min(uint8.length, cdOffset + cdSize);
    let parsed = 0;

    while (pos + 46 <= cdEnd && parsed < totalEntries) {
      if (
        uint8[pos] !== 0x50 ||
        uint8[pos + 1] !== 0x4b ||
        uint8[pos + 2] !== 0x01 ||
        uint8[pos + 3] !== 0x02
      ) {
        break;
      }
      const method = readU16(uint8, pos + 10);
      const compSize = readU32(uint8, pos + 20);
      const nameLen = readU16(uint8, pos + 28);
      const extraLen = readU16(uint8, pos + 30);
      const commentLen = readU16(uint8, pos + 32);
      const localHeaderOffset = readU32(uint8, pos + 42);
      const name = textDecoder.decode(uint8.subarray(pos + 46, pos + 46 + nameLen));

      pos += 46 + nameLen + extraLen + commentLen;
      parsed += 1;

      if (targetFilter && !targetFilter(name)) continue;
      if (localHeaderOffset + 30 > uint8.length) continue;

      const localNameLen = readU16(uint8, localHeaderOffset + 26);
      const localExtraLen = readU16(uint8, localHeaderOffset + 28);
      const dataStart = localHeaderOffset + 30 + localNameLen + localExtraLen;
      const dataEnd = Math.min(uint8.length, dataStart + compSize);
      if (dataStart > uint8.length || dataEnd < dataStart) continue;

      const slice = uint8.subarray(dataStart, dataEnd);
      if (method === 0) {
        entries.set(name, textDecoder.decode(slice));
      } else if (method === 8) {
        try {
          const inflated = await inflateRaw(slice);
          entries.set(name, textDecoder.decode(inflated));
        } catch (_) {}
      }
    }
    return entries;
  }

  // Fallback to local file headers if EOCD was truncated
  let offset = 0;
  while (offset + 30 < uint8.length) {
    if (
      uint8[offset] !== 0x50 ||
      uint8[offset + 1] !== 0x4b ||
      uint8[offset + 2] !== 0x03 ||
      uint8[offset + 3] !== 0x04
    ) {
      offset += 1;
      continue;
    }
    const method = readU16(uint8, offset + 8);
    const compSize = readU32(uint8, offset + 18);
    const nameLen = readU16(uint8, offset + 26);
    const extraLen = readU16(uint8, offset + 28);
    const dataStart = offset + 30 + nameLen + extraLen;
    if (dataStart >= uint8.length) break;
    const name = textDecoder.decode(uint8.subarray(offset + 30, Math.min(uint8.length, offset + 30 + nameLen)));
    let dataEnd = compSize > 0 ? dataStart + compSize : dataStart;
    if (compSize === 0) {
      for (let k = dataStart; k + 3 < uint8.length; k++) {
        if (uint8[k] === 0x50 && uint8[k + 1] === 0x4b && (uint8[k + 2] === 0x03 || uint8[k + 2] === 0x01 || uint8[k + 2] === 0x07)) {
          dataEnd = k;
          break;
        }
      }
      if (dataEnd === dataStart) dataEnd = uint8.length;
    }
    if (!targetFilter || targetFilter(name)) {
      const slice = uint8.subarray(dataStart, Math.min(dataEnd, uint8.length));
      if (method === 0) {
        entries.set(name, textDecoder.decode(slice));
      } else if (method === 8) {
        try {
          const inflated = await inflateRaw(slice);
          entries.set(name, textDecoder.decode(inflated));
        } catch (_) {}
      }
    }
    offset = Math.max(offset + 30, dataEnd);
  }
  return entries;
}

function colRefToIndex(ref) {
  const letters = String(ref || '').replace(/[^A-Za-z]/g, '').toUpperCase();
  if (!letters) return -1;
  let index = 0;
  for (let i = 0; i < letters.length; i++) {
    index = index * 26 + (letters.charCodeAt(i) - 64);
  }
  return index - 1;
}

function parseSharedStringsXml(xml) {
  const out = [];
  if (!xml) return out;
  const siRegex = /<si\b[^>]*>([\s\S]*?)<\/si>/g;
  let m;
  while ((m = siRegex.exec(xml)) !== null) {
    const inner = m[1];
    const tRegex = /<t\b[^>]*>([\s\S]*?)<\/t>/g;
    let tm;
    let combined = '';
    while ((tm = tRegex.exec(inner)) !== null) {
      combined += decodeXmlEntities(tm[1]);
    }
    out.push(combined);
  }
  return out;
}

function parseWorksheetXml(xml, sharedStrings) {
  const rows = [];
  if (!xml) return rows;
  const rowRegex = /<row\b[^>]*>([\s\S]*?)<\/row>/g;
  let rm;
  while ((rm = rowRegex.exec(xml)) !== null) {
    const rowInner = rm[1];
    const cells = [];
    const cellRegex = /<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g;
    let cm;
    let nextAutoCol = 0;
    while ((cm = cellRegex.exec(rowInner)) !== null) {
      const attrs = cm[1] || '';
      const body = cm[2] || '';
      const refMatch = /\br="([^"]+)"/.exec(attrs);
      const typeMatch = /\bt="([^"]+)"/.exec(attrs);
      const colIdx = refMatch ? colRefToIndex(refMatch[1]) : nextAutoCol;
      const targetCol = colIdx >= 0 ? colIdx : nextAutoCol;
      nextAutoCol = targetCol + 1;

      const cellType = typeMatch ? typeMatch[1] : '';
      let value = '';
      if (cellType === 'inlineStr') {
        const tRegex = /<t\b[^>]*>([\s\S]*?)<\/t>/g;
        let tm;
        while ((tm = tRegex.exec(body)) !== null) {
          value += decodeXmlEntities(tm[1]);
        }
      } else {
        const vMatch = /<v\b[^>]*>([\s\S]*?)<\/v>/.exec(body);
        const rawVal = vMatch ? decodeXmlEntities(vMatch[1]) : '';
        if (cellType === 's') {
          const idx = parseInt(rawVal, 10);
          value = Number.isFinite(idx) && sharedStrings[idx] !== undefined ? sharedStrings[idx] : '';
        } else if (cellType === 'b') {
          value = rawVal === '1' ? 'TRUE' : 'FALSE';
        } else {
          value = rawVal;
        }
      }

      while (cells.length <= targetCol) cells.push('');
      cells[targetCol] = String(value == null ? '' : value).trim();
    }
    if (cells.some(function (v) { return v !== ''; })) {
      rows.push(cells);
    }
  }
  return rows;
}

function parseSpreadsheetMlXml(xml) {
  const rows = [];
  const rowRegex = /<Row\b[^>]*>([\s\S]*?)<\/Row>/gi;
  let rm;
  while ((rm = rowRegex.exec(xml)) !== null) {
    const cells = [];
    const cellRegex = /<Cell\b([^>]*?)(?:\/>|>([\s\S]*?)<\/Cell>)/gi;
    let cm;
    let colIdx = 0;
    while ((cm = cellRegex.exec(rm[1])) !== null) {
      const attrs = cm[1] || '';
      const idxMatch = /ss:Index="(\d+)"/i.exec(attrs);
      if (idxMatch) {
        const explicit = parseInt(idxMatch[1], 10) - 1;
        if (explicit >= 0) colIdx = explicit;
      }
      const dataMatch = /<Data\b[^>]*>([\s\S]*?)<\/Data>/i.exec(cm[2] || '');
      const val = dataMatch ? decodeXmlEntities(dataMatch[1]).trim() : '';
      while (cells.length <= colIdx) cells.push('');
      cells[colIdx] = val;
      colIdx += 1;
    }
    if (cells.some(function (v) { return v !== ''; })) {
      rows.push(cells);
    }
  }
  return rows;
}

function detectDelimiter(sampleLine) {
  const counts = { ',': 0, ';': 0, '\t': 0 };
  let inQuotes = false;
  for (let i = 0; i < sampleLine.length; i++) {
    const ch = sampleLine[i];
    if (ch === '"') inQuotes = !inQuotes;
    else if (!inQuotes && ch in counts) counts[ch] += 1;
  }
  if (counts['\t'] > counts[','] && counts['\t'] >= counts[';']) return '\t';
  if (counts[';'] > counts[',']) return ';';
  return ',';
}

export function parseCsvText(rawText) {
  const text = String(rawText || '').replace(/^\uFEFF/, '');
  if (!text.trim()) return [];
  const firstNonEmptyLine = text.split(/\r?\n/).find(function (l) { return l.trim().length > 0; }) || '';
  const delim = detectDelimiter(firstNonEmptyLine);

  const rows = [];
  let row = [];
  let field = '';
  let inQuotes = false;

  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (inQuotes) {
      if (ch === '"') {
        if (text[i + 1] === '"') {
          field += '"';
          i += 1;
        } else {
          inQuotes = false;
        }
      } else {
        field += ch;
      }
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === delim) {
      row.push(field.trim());
      field = '';
    } else if (ch === '\r' || ch === '\n') {
      if (ch === '\r' && text[i + 1] === '\n') i += 1;
      row.push(field.trim());
      field = '';
      if (row.some(function (v) { return v !== ''; })) {
        rows.push(row);
      }
      row = [];
    } else {
      field += ch;
    }
  }
  row.push(field.trim());
  if (row.some(function (v) { return v !== ''; })) {
    rows.push(row);
  }
  return rows;
}

export async function parseSpreadsheetBuffer(uint8) {
  if (!uint8 || uint8.length === 0) {
    return { error: 'Uploaded file is empty', rows: [] };
  }

  // Legacy binary BIFF8 .xls (OLE2 Compound Document)
  if (
    uint8.length >= 8 &&
    uint8[0] === 0xd0 &&
    uint8[1] === 0xcf &&
    uint8[2] === 0x11 &&
    uint8[3] === 0xe0 &&
    uint8[4] === 0xa1 &&
    uint8[5] === 0xb1 &&
    uint8[6] === 0x1a &&
    uint8[7] === 0xe1
  ) {
    return {
      error: 'Legacy .xls binary format is not supported directly. Please save the spreadsheet as .xlsx (Excel Workbook) or .csv and upload again.',
      rows: [],
    };
  }

  // Modern Excel .xlsx (ZIP container)
  if (
    uint8.length >= 4 &&
    uint8[0] === 0x50 &&
    uint8[1] === 0x4b &&
    uint8[2] === 0x03 &&
    uint8[3] === 0x04
  ) {
    const entries = await extractZipEntries(uint8, function (name) {
      const lower = name.toLowerCase();
      return lower === 'xl/sharedstrings.xml' || /^xl\/worksheets\/sheet\d+\.xml$/.test(lower);
    });

    let sharedXml = '';
    const sheetNames = [];
    for (const key of entries.keys()) {
      const lower = key.toLowerCase();
      if (lower === 'xl/sharedstrings.xml') {
        sharedXml = entries.get(key) || '';
      } else if (/^xl\/worksheets\/sheet\d+\.xml$/.test(lower)) {
        sheetNames.push(key);
      }
    }
    sheetNames.sort(function (a, b) {
      const na = parseInt(a.replace(/\D/g, ''), 10) || 0;
      const nb = parseInt(b.replace(/\D/g, ''), 10) || 0;
      return na - nb;
    });

    if (sheetNames.length === 0) {
      return { error: 'No worksheet found inside the .xlsx file.', rows: [] };
    }
    const sharedStrings = parseSharedStringsXml(sharedXml);
    const allRows = [];
    for (const sheetKey of sheetNames) {
      const sheetRows = parseWorksheetXml(entries.get(sheetKey), sharedStrings);
      if (sheetRows.length > 0) {
        allRows.push.apply(allRows, sheetRows);
        break; // Use the first non-empty worksheet
      }
    }
    return { format: 'xlsx', rows: allRows };
  }

  // Plain text / SpreadsheetML XML / CSV / TSV
  const decoded = textDecoder.decode(uint8);
  if (/<Workbook\b/i.test(decoded) && /<Row\b/i.test(decoded)) {
    return { format: 'xml', rows: parseSpreadsheetMlXml(decoded) };
  }

  return { format: 'csv', rows: parseCsvText(decoded) };
}

export function cleanPhoneCell(raw) {
  let s = String(raw == null ? '' : raw).trim();
  if (!s) return '';
  // Excel frequently exports 10-digit numbers as scientific notation (e.g. 9.87654321E+09)
  if (/^\d+(?:\.\d+)?e[+-]?\d+$/i.test(s)) {
    const num = Number(s);
    if (Number.isFinite(num)) s = Math.round(num).toString();
  } else if (/^\d+\.0+$/.test(s)) {
    s = s.split('.')[0];
  }
  let digits = s.replace(/\D/g, '');
  if (digits.length === 12 && digits.startsWith('91') && /^[6-9]/.test(digits.slice(2))) {
    digits = digits.slice(2);
  } else if (digits.length === 11 && digits.startsWith('0') && /^[6-9]/.test(digits.slice(1))) {
    digits = digits.slice(1);
  }
  return digits;
}

export function indexToColLetter(index) {
  let n = Number(index);
  if (!Number.isInteger(n) || n < 0) return '';
  let out = '';
  n += 1;
  while (n > 0) {
    const rem = (n - 1) % 26;
    out = String.fromCharCode(65 + rem) + out;
    n = Math.floor((n - 1) / 26);
  }
  return out;
}

const HEADER_ALIASES = {
  name: ['name', 'full name', 'fullname', 'customer name', 'customer', 'client name', 'client', 'lead name', 'applicant', 'applicant name', 'party name', 'naam', 'contact name', 'person'],
  alternate_mobile_no: [
    'alternate mobile', 'alternate mobile no', 'alternate mobile no.', 'alternate mobile number',
    'alt mobile', 'alt mobile no', 'alt mobile no.', 'alt mobile number', 'alt no', 'alt no.',
    'alt phone', 'alt phone no', 'alternate phone', 'alternate phone no', 'alternate phone number',
    'alternate number', 'alternate contact', 'alt contact', 'alt contact no',
    'secondary mobile', 'secondary phone', 'secondary number', 'secondary contact',
    'second mobile', 'second number', 'second phone',
    'mobile 2', 'mobile no 2', 'mobile no. 2', 'mobile number 2', 'mob 2', 'mob no 2',
    'phone 2', 'phone no 2', 'phone number 2', 'contact 2', 'contact no 2', 'number 2',
    'other mobile', 'other number', 'other phone', 'whatsapp 2', 'whatsapp no 2',
    'additional mobile', 'additional phone', 'additional number',
  ],
  mobile_no: ['mobile', 'mobile no', 'mobile no.', 'mobile number', 'mob', 'mob no', 'mobile 1', 'mobile no 1', 'phone', 'phone no', 'phone number', 'phone 1', 'contact', 'contact no', 'contact number', 'contact 1', 'whatsapp', 'whatsapp no', 'number', 'cell', 'tel', 'telephone'],
  loan_amount: ['loan amount', 'amount', 'req amount', 'required amount', 'requirement', 'ticket size', 'loan amt'],
  loan_type: ['loan type', 'product', 'product type', 'category', 'loan category', 'loan'],
  referred_by: ['referred by', 'referrer', 'source', 'lead source', 'reference', 'campaign', 'dsa', 'channel'],
  description: ['description', 'remarks', 'remark', 'notes', 'note', 'comment', 'comments', 'summary', 'call summary', 'details', 'city', 'location', 'address'],
  status: ['status', 'lead status', 'stage'],
  assigned_to: ['assigned to', 'executive', 'calling executive', 'telecaller', 'agent', 'owner'],
};

function normalizeHeader(h) {
  return String(h == null ? '' : h)
    .trim()
    .toLowerCase()
    .replace(/[_-]+/g, ' ')
    .replace(/\s+/g, ' ');
}

function matchHeaderField(headerCell) {
  const norm = normalizeHeader(headerCell);
  if (!norm) return null;
  for (const field of Object.keys(HEADER_ALIASES)) {
    const aliases = HEADER_ALIASES[field];
    if (aliases.includes(norm)) return field;
  }
  const looksLikeAlt =
    norm.includes('alt') ||
    norm.includes('second') ||
    norm.includes('other') ||
    norm.includes('additional') ||
    /\b2\b/.test(norm);
  const looksLikePhone =
    norm.includes('mobile') ||
    norm.includes('mob') ||
    norm.includes('phone') ||
    norm.includes('whatsapp') ||
    norm.includes('contact') ||
    norm.includes('number') ||
    /\bno\.?\b/.test(norm);
  if (looksLikeAlt && looksLikePhone) {
    return 'alternate_mobile_no';
  }
  // Partial fallbacks for descriptive headers like "Customer Mobile Number (10 Digit)"
  if (norm.includes('mobile') || norm.includes('phone') || norm.includes('whatsapp') || norm.includes('contact no')) {
    return 'mobile_no';
  }
  if (norm.includes('name') && !norm.includes('bank') && !norm.includes('company') && !norm.includes('referrer')) {
    return 'name';
  }
  if (norm.includes('amount') || norm.includes('ticket')) return 'loan_amount';
  if (norm.includes('loan type') || norm.includes('product')) return 'loan_type';
  if (norm.includes('refer') || norm.includes('source') || norm.includes('campaign')) return 'referred_by';
  if (norm.includes('remark') || norm.includes('note') || norm.includes('desc') || norm.includes('comment') || norm.includes('city')) return 'description';
  return null;
}

function isPhoneLikeCell(raw) {
  const trimmed = String(raw == null ? '' : raw).trim();
  if (!trimmed) return false;
  const phone = cleanPhoneCell(trimmed);
  return phone.length >= 10 && phone.length <= 15 && /^[\d+\-\s().eE]+$/.test(trimmed);
}

export function extractDailyLeadsFromRows(rows, options) {
  const opts = options || {};
  const maxRows = opts.maxRows || 2000;
  const altColOpt = opts.altMobileCol;
  const altColDisabled = altColOpt === 'none' || altColOpt === -1 || altColOpt === false;
  const explicitAltCol =
    !altColDisabled && altColOpt !== undefined && altColOpt !== null && altColOpt !== '' && altColOpt !== 'auto'
      ? Number(altColOpt)
      : null;

  if (!Array.isArray(rows) || rows.length === 0) {
    return {
      totalRows: 0,
      hasHeader: false,
      columns: [],
      detectedColumns: {},
      alternateMobileCount: 0,
      validLeads: [],
      invalidRows: [],
    };
  }

  let headerRowIndex = -1;
  let colMap = {};
  const scanLimit = Math.min(5, rows.length);
  for (let r = 0; r < scanLimit; r++) {
    const candidate = {};
    const row = rows[r] || [];
    for (let c = 0; c < row.length; c++) {
      const matched = matchHeaderField(row[c]);
      if (!matched) continue;
      if (candidate[matched] === undefined) {
        candidate[matched] = c;
      } else if (matched === 'mobile_no' && candidate.alternate_mobile_no === undefined) {
        // Second phone/mobile header in the same sheet (e.g. "Mobile | Mobile" or "Phone | WhatsApp")
        candidate.alternate_mobile_no = c;
      }
    }
    if (candidate.mobile_no !== undefined || (candidate.name !== undefined && Object.keys(candidate).length >= 2)) {
      headerRowIndex = r;
      colMap = candidate;
      break;
    }
  }

  const hasHeader = headerRowIndex >= 0;
  const startRow = hasHeader ? headerRowIndex + 1 : 0;

  const sampleRows = rows.slice(startRow, Math.min(rows.length, startRow + 50));
  const maxCols = Math.max(
    hasHeader && rows[headerRowIndex] ? rows[headerRowIndex].length : 0,
    sampleRows.reduce(function (m, r) { return Math.max(m, (r || []).length); }, 0)
  );

  // Build column descriptors so UI can display & let user pick any Excel column
  const columns = [];
  const headerRow = hasHeader ? (rows[headerRowIndex] || []) : [];
  for (let c = 0; c < maxCols; c++) {
    columns.push({
      index: c,
      letter: indexToColLetter(c),
      header: hasHeader ? String(headerRow[c] || '').trim() : '',
    });
  }

  // Heuristic column detection when spreadsheet has no header row or missing primary/alternate mobile columns
  const phoneScore = new Array(maxCols).fill(0);
  const nonPhoneScore = new Array(maxCols).fill(0);
  const nameScore = new Array(maxCols).fill(0);

  for (const r of sampleRows) {
    for (let c = 0; c < maxCols; c++) {
      const raw = String((r && r[c]) || '').trim();
      if (!raw) continue;
      if (isPhoneLikeCell(raw)) {
        phoneScore[c] += 1;
      } else {
        nonPhoneScore[c] += 1;
        if (/[a-zA-Z\u0900-\u097F]{2,}/.test(raw)) {
          nameScore[c] += 1;
        }
      }
    }
  }

  if (colMap.mobile_no === undefined) {
    let bestPhoneCol = -1;
    let bestScore = 0;
    for (let c = 0; c < maxCols; c++) {
      if (phoneScore[c] > bestScore) {
        bestScore = phoneScore[c];
        bestPhoneCol = c;
      }
    }
    if (bestPhoneCol >= 0) colMap.mobile_no = bestPhoneCol;
  }

  if (colMap.name === undefined) {
    let bestNameCol = -1;
    let bestScore = 0;
    for (let c = 0; c < maxCols; c++) {
      if (c === colMap.mobile_no || c === colMap.alternate_mobile_no) continue;
      if (nameScore[c] > bestScore) {
        bestScore = nameScore[c];
        bestNameCol = c;
      }
    }
    if (bestNameCol >= 0) colMap.name = bestNameCol;
  }

  // Alternate mobile column resolution:
  //   1) Explicit user choice from UI dropdown (none or specific column index)
  //   2) Auto-detected from header
  //   3) Next-column heuristic: if the column immediately next to mobile_no (mobile_no + 1)
  //      is unassigned and contains 10-15 digit phone numbers for the same person, auto-map it!
  if (altColDisabled) {
    delete colMap.alternate_mobile_no;
  } else if (Number.isInteger(explicitAltCol) && explicitAltCol >= 0 && explicitAltCol < maxCols && explicitAltCol !== colMap.mobile_no) {
    colMap.alternate_mobile_no = explicitAltCol;
  } else if (colMap.alternate_mobile_no === undefined && colMap.mobile_no !== undefined) {
    const usedCols = new Set(Object.values(colMap));
    const nextCol = colMap.mobile_no + 1;
    if (
      nextCol < maxCols &&
      !usedCols.has(nextCol) &&
      phoneScore[nextCol] >= 1 &&
      phoneScore[nextCol] >= nonPhoneScore[nextCol]
    ) {
      colMap.alternate_mobile_no = nextCol;
    } else {
      let bestAltCol = -1;
      let bestAltScore = 0;
      for (let c = 0; c < maxCols; c++) {
        if (usedCols.has(c)) continue;
        if (phoneScore[c] >= 1 && phoneScore[c] >= nonPhoneScore[c] && phoneScore[c] > bestAltScore) {
          bestAltScore = phoneScore[c];
          bestAltCol = c;
        }
      }
      if (bestAltCol >= 0) {
        colMap.alternate_mobile_no = bestAltCol;
      }
    }
  }

  const validLeads = [];
  const invalidRows = [];
  const dataRows = rows.slice(startRow, startRow + maxRows);
  let alternateMobileCount = 0;

  for (let i = 0; i < dataRows.length; i++) {
    const row = dataRows[i] || [];
    const excelRowNum = startRow + i + 1;
    if (!row.some(function (v) { return String(v || '').trim() !== ''; })) continue;

    const rawName = colMap.name !== undefined ? String(row[colMap.name] || '').trim() : '';
    const rawMobile = colMap.mobile_no !== undefined ? String(row[colMap.mobile_no] || '').trim() : '';
    const mobile = cleanPhoneCell(rawMobile);

    if (!mobile || mobile.length < 10 || mobile.length > 15) {
      invalidRows.push({
        rowNumber: excelRowNum,
        name: rawName,
        mobile_no: rawMobile,
        reason: !rawMobile ? 'Missing mobile number' : 'Invalid mobile number (requires 10-15 digits)',
      });
      continue;
    }

    const rawAltMobile = (!altColDisabled && colMap.alternate_mobile_no !== undefined)
      ? String(row[colMap.alternate_mobile_no] || '').trim()
      : '';
    const cleanedAlt = cleanPhoneCell(rawAltMobile);
    const alternateMobile = (cleanedAlt.length >= 10 && cleanedAlt.length <= 15 && cleanedAlt !== mobile)
      ? cleanedAlt
      : '';
    if (alternateMobile) alternateMobileCount += 1;

    const name = rawName || ('Lead ' + mobile.slice(-4));
    const lead = {
      rowNumber: excelRowNum,
      name: name.slice(0, 160),
      mobile_no: mobile,
      alternate_mobile_no: alternateMobile,
      loan_amount: colMap.loan_amount !== undefined ? String(row[colMap.loan_amount] || '').trim().slice(0, 64) : '',
      loan_type: colMap.loan_type !== undefined ? String(row[colMap.loan_type] || '').trim().slice(0, 80) : '',
      referred_by: colMap.referred_by !== undefined ? String(row[colMap.referred_by] || '').trim().slice(0, 160) : '',
      description: colMap.description !== undefined ? String(row[colMap.description] || '').trim().slice(0, 4000) : '',
      status: colMap.status !== undefined ? String(row[colMap.status] || '').trim() : 'New',
      assigned_to: colMap.assigned_to !== undefined ? String(row[colMap.assigned_to] || '').trim().slice(0, 120) : '',
    };
    validLeads.push(lead);
  }

  return {
    totalRows: dataRows.length,
    hasHeader: hasHeader,
    columns: columns,
    detectedColumns: colMap,
    alternateMobileCount: alternateMobileCount,
    validLeads: validLeads,
    invalidRows: invalidRows,
  };
}
