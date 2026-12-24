import 'dart:convert';
import 'dart:js_interop';

import 'ai_promo_video_renderer.dart';

@JS('dhankundRenderBannerPng')
external JSPromise<JSString> _dhankundRenderBannerPng(JSString configJson);

@JS('dhankundRenderPromoVideo')
external JSPromise<JSString> _dhankundRenderPromoVideo(JSString configJson);

RenderedMediaBytes? _parseRenderedJson(String raw) {
  if (raw.trim().isEmpty) return null;
  final decoded = jsonDecode(raw);
  if (decoded is! Map) return null;
  final b64 = (decoded['base64'] ?? '').toString();
  if (b64.isEmpty) return null;
  final bytes = base64Decode(b64);
  if (bytes.isEmpty) return null;
  return RenderedMediaBytes(
    bytes: bytes,
    ext: (decoded['ext'] ?? 'png').toString(),
    mime: (decoded['mime'] ?? 'application/octet-stream').toString(),
  );
}

Future<RenderedMediaBytes?> renderAiBannerPngImpl(Map<String, dynamic> config) async {
  final jsStr = await _dhankundRenderBannerPng(jsonEncode(config).toJS).toDart;
  return _parseRenderedJson(jsStr.toDart);
}

Future<RenderedMediaBytes?> renderAiPromoVideoImpl(Map<String, dynamic> config) async {
  final jsStr = await _dhankundRenderPromoVideo(jsonEncode(config).toJS).toDart;
  return _parseRenderedJson(jsStr.toDart);
}
