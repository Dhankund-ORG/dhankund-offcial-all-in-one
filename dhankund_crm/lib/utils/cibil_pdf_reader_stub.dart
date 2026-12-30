import 'dart:typed_data';

import 'cibil_pdf_reader.dart';

Future<CibilPdfReadResult> extractCibilPdfTextImpl(
  Uint8List pdfBytes, {
  String? password,
}) async {
  return const CibilPdfReadResult(fallbackToServer: true);
}
