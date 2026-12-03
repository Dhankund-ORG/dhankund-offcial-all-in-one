import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a signed or public document URL in the browser / external viewer.
///
/// Private R2 objects only ever reach this point as a short-lived signed URL,
/// so nothing is cached or shared beyond that link.
Future<void> openDocumentLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not open this document.')));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not open this document. $e')));
  }
}

/// Copies a document link so an admin can paste it into email or WhatsApp.
Future<void> copyDocumentLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: url));
  messenger.showSnackBar(const SnackBar(content: Text('Document link copied.')));
}
