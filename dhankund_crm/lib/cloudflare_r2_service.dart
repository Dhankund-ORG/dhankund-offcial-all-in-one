import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'api_service.dart';

class DocumentPreviewResult {
  final String url;
  final Uint8List? bytes;
  final String contentType;
  final String? error;

  const DocumentPreviewResult({
    required this.url,
    this.bytes,
    this.contentType = '',
    this.error,
  });

  bool get isImage {
    final ct = contentType.toLowerCase();
    if (ct.startsWith('image/')) return true;
    final cleanPath = url.split('?').first.split('#').first.toLowerCase();
    return cleanPath.endsWith('.png') ||
        cleanPath.endsWith('.jpg') ||
        cleanPath.endsWith('.jpeg') ||
        cleanPath.endsWith('.webp') ||
        cleanPath.endsWith('.gif');
  }
}

class CloudflareR2Service {
  String get baseUrl => ApiClient.baseUrl;

  Future<String?> uploadDocument(
    String fileName,
    Uint8List fileBytes, {
    String contentType = 'application/octet-stream',
  }) async {
    try {
      final uri = Uri.parse(baseUrl + '/api/v1/upload?filename=' + Uri.encodeQueryComponent(fileName));
      final headers = <String, String>{
        'Content-Type': contentType,
        if (ApiClient.token != null) 'Authorization': 'Bearer ' + ApiClient.token!,
      };
      final response = await http.post(uri, headers: headers, body: fileBytes);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data is Map && data['url'] != null) {
          return data['url'].toString();
        }
        return null;
      }
      debugPrint('R2 upload failed: ' + response.statusCode.toString() + ' ' + response.body);
      return null;
    } catch (e) {
      debugPrint('R2 upload error: ' + e.toString());
      return null;
    }
  }

  /// Extracts a clean R2 object key from a bare key, `/api/v1/download/...`
  /// path, or full Worker URL (stripping `?exp=...` query strings safely).
  /// Returns null when [raw] is a third-party external URL (not hosted on our API).
  String? extractR2Key(String raw) {
    var val = raw.trim();
    if (val.isEmpty) return null;

    const downloadMarker = '/api/v1/download/';
    final dIdx = val.indexOf(downloadMarker);
    if (dIdx >= 0) {
      val = val.substring(dIdx + downloadMarker.length);
    } else if (val.startsWith('http://') || val.startsWith('https://')) {
      // External non-API URL (e.g. legacy external storage) — use directly.
      return null;
    }

    val = val.split('?').first.split('#').first;
    while (val.startsWith('/')) {
      val = val.substring(1);
    }
    try {
      val = Uri.decodeComponent(val);
    } catch (_) {}
    while (val.startsWith('/')) {
      val = val.substring(1);
    }
    return val.isEmpty ? null : val;
  }

  Future<String?> getBankerDocumentUrl(String documentKey) async {
    final trimmed = documentKey.trim();
    if (trimmed.isEmpty) return null;

    final key = extractR2Key(trimmed);
    if (key == null) {
      // External direct URL (already full https:// link)
      return trimmed;
    }

    try {
      // Use ApiClient.post so expired sessions automatically refresh their JWT.
      final data = await ApiClient.post('/api/v1/files/sign', {'key': key});
      if (data is Map && data['url'] != null) {
        final url = data['url'].toString();
        return url.startsWith('http') ? url : baseUrl + url;
      }
      return null;
    } catch (e) {
      debugPrint('R2 sign error for "$key": $e');
      return null;
    }
  }

  /// Resolves a signed URL and downloads preview bytes with auth fallback so
  /// Flutter Web CanvasKit renders private images reliably without CORS issues.
  Future<DocumentPreviewResult> loadDocumentPreview(String documentKey) async {
    final signedUrl = await getBankerDocumentUrl(documentKey);
    if (signedUrl == null || signedUrl.isEmpty) {
      return const DocumentPreviewResult(
        url: '',
        error: 'Could not locate or authorize this proof file. Ask the user to re-upload via Send Back.',
      );
    }

    try {
      final response = await http.get(
        Uri.parse(signedUrl),
        headers: {
          if (ApiClient.token != null && signedUrl.startsWith(baseUrl))
            'Authorization': 'Bearer ' + ApiClient.token!,
        },
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final ct = response.headers['content-type'] ?? '';
        return DocumentPreviewResult(
          url: signedUrl,
          bytes: response.bodyBytes,
          contentType: ct,
        );
      }
      return DocumentPreviewResult(
        url: signedUrl,
        error: 'Preview returned HTTP ${response.statusCode}. Try Open Document below.',
      );
    } catch (e) {
      // Even if browser XHR blocks an external URL, Open Document in a new tab still works.
      return DocumentPreviewResult(
        url: signedUrl,
        error: null,
      );
    }
  }
}
