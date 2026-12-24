import 'dart:typed_data';

import 'ai_promo_video_renderer_stub.dart'
    if (dart.library.js_interop) 'ai_promo_video_renderer_web.dart' as impl;

class RenderedMediaBytes {
  final Uint8List bytes;
  final String ext;
  final String mime;

  const RenderedMediaBytes({
    required this.bytes,
    required this.ext,
    required this.mime,
  });
}

Future<RenderedMediaBytes?> renderAiBannerPng(Map<String, dynamic> config) =>
    impl.renderAiBannerPngImpl(config);

Future<RenderedMediaBytes?> renderAiPromoVideo(Map<String, dynamic> config) =>
    impl.renderAiPromoVideoImpl(config);
