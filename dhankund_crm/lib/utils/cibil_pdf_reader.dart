import 'dart:typed_data';

import 'cibil_pdf_reader_stub.dart'
    if (dart.library.js_interop) 'cibil_pdf_reader_web.dart' as impl;

class CibilPdfReadResult {
  final String text;
  final int pageCount;
  final bool passwordRequired;
  final bool incorrectPassword;
  final bool fallbackToServer;
  final String? error;

  const CibilPdfReadResult({
    this.text = '',
    this.pageCount = 0,
    this.passwordRequired = false,
    this.incorrectPassword = false,
    this.fallbackToServer = false,
    this.error,
  });
}

Future<CibilPdfReadResult> extractCibilPdfTextInBrowser(
  Uint8List pdfBytes, {
  String? password,
}) =>
    impl.extractCibilPdfTextImpl(pdfBytes, password: password);
