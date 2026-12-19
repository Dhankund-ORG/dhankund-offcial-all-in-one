// Zero-dependency genuine OOXML (.xlsx) workbook builder for Cloudflare Workers.
// Produces valid PKWARE ZIP archives containing standard ECMA-376 OpenXML parts
// so Microsoft Excel (Windows, Mac, Android, iOS), Google Sheets, WPS, and
// LibreOffice open downloaded files cleanly without format/corruption warnings.

const textEncoder = new TextEncoder();

// Precompute IEEE 802.3 CRC32 lookup table
const CRC32_TABLE = new Uint32Array(256);
for (let i = 0; i < 256; i++) {
  let c = i;
  for (let k = 0; k < 8; k++) {
    c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  }
  CRC32_TABLE[i] = c >>> 0;
}

function crc32(bytes) {
  let crc = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) {
    crc = CRC32_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function writeU16LE(view, offset, val) {
  view.setUint16(offset, val & 0xffff, true);
}

function writeU32LE(view, offset, val) {
  view.setUint32(offset, val >>> 0, true);
}

/**
 * Packages an array of `{ name: string, data: Uint8Array | string }` entries
 * into a valid STORE-mode ZIP archive (Uint8Array).
 */
export function buildZipArchive(entries) {
  const localParts = [];
  const centralParts = [];
  let offset = 0;

  // Fixed valid DOS timestamp (2026-01-01 00:00:00)
  const dosTime = 0x0000;
  const dosDate = 0x5c21;

  for (const entry of entries) {
    const nameBytes = textEncoder.encode(entry.name);
    const dataBytes = typeof entry.data === 'string'
      ? textEncoder.encode(entry.data)
      : (entry.data instanceof Uint8Array ? entry.data : new Uint8Array(entry.data));
    const crc = crc32(dataBytes);
    const size = dataBytes.length;

    // Local File Header (30 bytes + nameBytes)
    const localHeader = new Uint8Array(30 + nameBytes.length);
    const lv = new DataView(localHeader.buffer);
    writeU32LE(lv, 0, 0x04034b50); // signature
    writeU16LE(lv, 4, 20);         // version needed (2.0)
    writeU16LE(lv, 6, 0x0800);     // UTF-8 filename flag
    writeU16LE(lv, 8, 0);          // compression method: STORE
    writeU16LE(lv, 10, dosTime);
    writeU16LE(lv, 12, dosDate);
    writeU32LE(lv, 14, crc);
    writeU32LE(lv, 18, size);      // compressed size
    writeU32LE(lv, 22, size);      // uncompressed size
    writeU16LE(lv, 26, nameBytes.length);
    writeU16LE(lv, 28, 0);         // extra field length
    localHeader.set(nameBytes, 30);

    localParts.push(localHeader, dataBytes);

    // Central Directory Header (46 bytes + nameBytes)
    const centralHeader = new Uint8Array(46 + nameBytes.length);
    const cv = new DataView(centralHeader.buffer);
    writeU32LE(cv, 0, 0x02014b50); // signature
    writeU16LE(cv, 4, 20);         // version made by
    writeU16LE(cv, 6, 20);         // version needed
    writeU16LE(cv, 8, 0x0800);     // UTF-8 filename flag
    writeU16LE(cv, 10, 0);         // STORE
    writeU16LE(cv, 12, dosTime);
    writeU16LE(cv, 14, dosDate);
    writeU32LE(cv, 16, crc);
    writeU32LE(cv, 20, size);
    writeU32LE(cv, 24, size);
    writeU16LE(cv, 28, nameBytes.length);
    writeU16LE(cv, 30, 0);         // extra length
    writeU16LE(cv, 32, 0);         // comment length
    writeU16LE(cv, 34, 0);         // disk number start
    writeU16LE(cv, 36, 0);         // internal file attributes
    writeU32LE(cv, 38, 0);         // external file attributes
    writeU32LE(cv, 42, offset);    // relative offset of local header
    centralHeader.set(nameBytes, 46);

    centralParts.push(centralHeader);
    offset += localHeader.length + dataBytes.length;
  }

  let centralSize = 0;
  for (const part of centralParts) centralSize += part.length;

  // End of Central Directory Record (22 bytes)
  const eocd = new Uint8Array(22);
  const ev = new DataView(eocd.buffer);
  writeU32LE(ev, 0, 0x06054b50);
  writeU16LE(ev, 4, 0);
  writeU16LE(ev, 6, 0);
  writeU16LE(ev, 8, entries.length);
  writeU16LE(ev, 10, entries.length);
  writeU32LE(ev, 12, centralSize);
  writeU32LE(ev, 16, offset);
  writeU16LE(ev, 20, 0);

  const totalSize = offset + centralSize + eocd.length;
  const output = new Uint8Array(totalSize);
  let cursor = 0;
  for (const p of localParts) {
    output.set(p, cursor);
    cursor += p.length;
  }
  for (const p of centralParts) {
    output.set(p, cursor);
    cursor += p.length;
  }
  output.set(eocd, cursor);
  return output;
}

/**
 * Escapes XML entities and removes XML 1.0 illegal control chars so Excel
 * never rejects the worksheet XML as corrupted.
 */
export function escapeXmlText(value) {
  return String(value == null ? '' : value)
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&apos;');
}

export function columnIndexToLetter(zeroBasedIndex) {
  let n = zeroBasedIndex + 1;
  let letters = '';
  while (n > 0) {
    const rem = (n - 1) % 26;
    letters = String.fromCharCode(65 + rem) + letters;
    n = Math.floor((n - 1) / 26);
  }
  return letters;
}

function sanitizeSheetName(rawName, usedNames, index) {
  let clean = String(rawName || `Sheet${index + 1}`)
    .replace(/[\[\]:*?\/\\]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (!clean) clean = `Sheet${index + 1}`;
  if (clean.length > 31) clean = clean.slice(0, 31).trim();
  let candidate = clean;
  let suffix = 2;
  while (usedNames.has(candidate.toLowerCase())) {
    const tag = ` ${suffix++}`;
    candidate = clean.slice(0, Math.max(1, 31 - tag.length)) + tag;
  }
  usedNames.add(candidate.toLowerCase());
  return candidate;
}

function buildWorksheetXml(sheet) {
  const headers = Array.isArray(sheet.headers) ? sheet.headers : [];
  const rows = Array.isArray(sheet.rows) ? sheet.rows : [];
  const colCount = Math.max(
    headers.length,
    rows.reduce((max, r) => Math.max(max, Array.isArray(r) ? r.length : 0), 0),
    1
  );

  // Track max text width per column for clean auto-sizing
  const colWidths = new Array(colCount).fill(12);
  for (let c = 0; c < headers.length; c++) {
    const len = String(headers[c] ?? '').length + 4;
    if (len > colWidths[c]) colWidths[c] = len;
  }
  for (const r of rows) {
    if (!Array.isArray(r)) continue;
    for (let c = 0; c < r.length; c++) {
      const cell = r[c];
      const raw = (cell && typeof cell === 'object' && 'v' in cell) ? cell.v : cell;
      const len = String(raw ?? '').length + 3;
      if (len > colWidths[c]) colWidths[c] = len;
    }
  }

  const colsXml = colWidths
    .map((w, idx) => `<col min="${idx + 1}" max="${idx + 1}" width="${Math.min(48, Math.max(11, w))}" customWidth="1"/>`)
    .join('');

  const xmlRows = [];
  let rowIndex = 1;

  if (headers.length > 0) {
    const headerCells = headers.map((h, c) => {
      const ref = `${columnIndexToLetter(c)}${rowIndex}`;
      return `<c r="${ref}" t="inlineStr" s="1"><is><t xml:space="preserve">${escapeXmlText(h)}</t></is></c>`;
    }).join('');
    xmlRows.push(`<row r="${rowIndex}" ht="24" customHeight="1">${headerCells}</row>`);
    rowIndex++;
  }

  for (const row of rows) {
    if (!Array.isArray(row)) continue;
    const isHighlightRow = row._highlight === true;
    const cellsXml = row.map((cell, c) => {
      const ref = `${columnIndexToLetter(c)}${rowIndex}`;
      let val = cell;
      let styleOverride = null;
      if (cell && typeof cell === 'object' && 'v' in cell) {
        val = cell.v;
        styleOverride = cell.s ?? null;
      }
      if (typeof val === 'number' && Number.isFinite(val)) {
        const s = styleOverride != null ? styleOverride : (isHighlightRow ? 4 : 3);
        return `<c r="${ref}" t="n" s="${s}"><v>${val}</v></c>`;
      }
      const s = styleOverride != null ? styleOverride : (isHighlightRow ? 2 : 0);
      return `<c r="${ref}" t="inlineStr" s="${s}"><is><t xml:space="preserve">${escapeXmlText(val)}</t></is></c>`;
    }).join('');
    xmlRows.push(`<row r="${rowIndex}" ht="20" customHeight="1">${cellsXml}</row>`);
    rowIndex++;
  }

  const lastCol = columnIndexToLetter(colCount - 1);
  const lastRow = Math.max(1, rowIndex - 1);
  const freezeXml = headers.length > 0
    ? '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
    : '<sheetViews><sheetView workbookViewId="0"/></sheetViews>';
  const filterXml = headers.length > 0
    ? `<autoFilter ref="A1:${lastCol}${lastRow}"/>`
    : '';

  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">` +
    `<dimension ref="A1:${lastCol}${lastRow}"/>` +
    freezeXml +
    `<sheetFormatPr defaultRowHeight="20"/>` +
    `<cols>${colsXml}</cols>` +
    `<sheetData>${xmlRows.join('')}</sheetData>` +
    filterXml +
    `</worksheet>`;
}

const STYLES_XML = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="3">
    <font><sz val="11"/><color rgb="FF0F172A"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
    <font><b/><sz val="11"/><color rgb="FF1E3A8A"/><name val="Calibri"/></font>
  </fonts>
  <fills count="4">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF1E3A8A"/><bgColor indexed="64"/></patternFill></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FFEEF2FF"/><bgColor indexed="64"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border>
      <left style="thin"><color rgb="FFE2E8F0"/></left>
      <right style="thin"><color rgb="FFE2E8F0"/></right>
      <top style="thin"><color rgb="FFE2E8F0"/></top>
      <bottom style="thin"><color rgb="FFE2E8F0"/></bottom>
      <diagonal/>
    </border>
  </borders>
  <cellStyleXfs count="1">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
  </cellStyleXfs>
  <cellXfs count="5">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
    <xf numFmtId="0" fontId="2" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center"/></xf>
    <xf numFmtId="3" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
    <xf numFmtId="3" fontId="2" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center"/></xf>
  </cellXfs>
  <cellStyles count="1">
    <cellStyle name="Normal" xfId="0" builtinId="0"/>
  </cellStyles>
</styleSheet>`;

/**
 * Builds a complete genuine OOXML .xlsx workbook Uint8Array from an array of sheets:
 * `[{ name: 'Sheet Name', headers: ['Col1', ...], rows: [[val1, ...], ...] }]`
 */
export function buildXlsxWorkbook(sheetsInput) {
  const input = (Array.isArray(sheetsInput) && sheetsInput.length > 0)
    ? sheetsInput
    : [{ name: 'Sheet1', headers: ['Info'], rows: [['No data available']] }];

  const usedNames = new Set();
  const normalizedSheets = input.map((s, idx) => ({
    name: sanitizeSheetName(s.name, usedNames, idx),
    headers: s.headers || [],
    rows: s.rows || [],
    index: idx + 1,
  }));

  const contentTypesOverrides = normalizedSheets
    .map((s) => `<Override PartName="/xl/worksheets/sheet${s.index}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`)
    .join('');

  const contentTypesXml = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">` +
    `<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>` +
    `<Default Extension="xml" ContentType="application/xml"/>` +
    `<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>` +
    `<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>` +
    contentTypesOverrides +
    `</Types>`;

  const rootRelsXml = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">` +
    `<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>` +
    `</Relationships>`;

  const sheetDefsXml = normalizedSheets
    .map((s) => `<sheet name="${escapeXmlText(s.name)}" sheetId="${s.index}" r:id="rId${s.index}"/>`)
    .join('');

  const workbookXml = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">` +
    `<sheets>${sheetDefsXml}</sheets>` +
    `</workbook>`;

  const sheetRelsXml = normalizedSheets
    .map((s) => `<Relationship Id="rId${s.index}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${s.index}.xml"/>`)
    .join('');
  const stylesRelId = normalizedSheets.length + 1;

  const workbookRelsXml = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>` +
    `<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">` +
    sheetRelsXml +
    `<Relationship Id="rId${stylesRelId}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>` +
    `</Relationships>`;

  const zipEntries = [
    { name: '[Content_Types].xml', data: contentTypesXml },
    { name: '_rels/.rels', data: rootRelsXml },
    { name: 'xl/workbook.xml', data: workbookXml },
    { name: 'xl/_rels/workbook.xml.rels', data: workbookRelsXml },
    { name: 'xl/styles.xml', data: STYLES_XML },
  ];

  for (const s of normalizedSheets) {
    zipEntries.push({
      name: `xl/worksheets/sheet${s.index}.xml`,
      data: buildWorksheetXml(s),
    });
  }

  return buildZipArchive(zipEntries);
}

export const XLSX_MIME_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
