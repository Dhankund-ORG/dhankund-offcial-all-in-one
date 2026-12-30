import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'cibil_pdf_reader.dart';

@JS('dhankundExtractPdfText')
external JSPromise<JSString> _dhankundExtractPdfText(
  JSString base64Pdf,
  JSString password,
);

Future<CibilPdfReadResult> extractCibilPdfTextImpl(
  Uint8List pdfBytes, {
  String? password,
}) async {
  try {
    final b64 = base64Encode(pdfBytes);
    final raw = (await _dhankundExtractPdfText(
      b64.toJS,
      (password ?? '').toJS,
    ).toDart)
        .toDart;
    if (raw.trim().isEmpty) {
      return const CibilPdfReadResult(fallbackToServer: true);
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return const CibilPdfReadResult(fallbackToServer: true);
    }
    return CibilPdfReadResult(
      text: (decoded['text'] ?? '').toString(),
      pageCount: (decoded['pageCount'] as num?)?.toInt() ?? 0,
      passwordRequired: decoded['passwordRequired'] == true,
      incorrectPassword: decoded['incorrectPassword'] == true,
      fallbackToServer: decoded['fallback'] == true,
      error: decoded['error']?.toString(),
    );
  } catch (e) {
    return CibilPdfReadResult(
      fallbackToServer: true,
      error: e.toString(),
    );
  }
}
