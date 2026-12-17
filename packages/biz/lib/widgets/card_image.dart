import 'dart:ui' as ui;

import 'package:biz/card_image_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

/// 统一卡片图片组件。
///
/// 只负责 UI：图片的磁盘/网络缓存由 [CacheManager]（flutter_cache_manager）
/// 处理，解码后的内存缓存交给 Flutter [ImageCache]；与 Flame 侧
/// CardComponent 通过同一个 [CardImageLoader.provider] 共享缓存 key。
class CardImage extends StatelessWidget {
  final int code;
  final double width;
  final double height;
  final BoxFit fit;
  final bool showCodeFallback;

  const CardImage({
    super.key,
    required this.code,
    this.width = 65,
    this.height = 90,
    this.fit = BoxFit.cover,
    this.showCodeFallback = true,
  });

  String get _url => CardImageLoader.I.urlFor(code);

  static int _decodeWidth(double displayWidth) =>
      (displayWidth * 2).round().clamp(256, 1024);

  @override
  Widget build(BuildContext context) {
    final w = width;
    final h = height;
    // 无有效卡密时不发请求，渲染静态占位
    if (code <= 0) {
      return const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: Color(0xFF8B9BB4),
          size: 40,
        ),
      );
    }
    final provider = CardImageLoader.I.provider(
      code,
      targetWidth: _decodeWidth(w),
    );

    Widget content;
    if (provider == null || _url.isEmpty) {
      content = _placeholder();
    } else {
      content = Image(
        image: provider,
        width: w,
        height: h,
        fit: fit,
        filterQuality: ui.FilterQuality.low,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          if (frame == null) return _placeholder();
          return child;
        },
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          final total = progress.expectedTotalBytes;
          return _placeholder(
            progress: total != null && total > 0
                ? progress.cumulativeBytesLoaded / total
                : null,
          );
        },
        errorBuilder: (context, error, stackTrace) => _placeholder(),
      );
    }

    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.grey),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(4), child: content),
    );
  }

  Widget _placeholder({double? progress}) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.blueGrey.shade700, Colors.blueGrey.shade900],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (progress != null)
              SizedBox(
                width: width * 0.3,
                height: width * 0.3,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2,
                  color: Colors.white54,
                ),
              ),
            if (showCodeFallback) ...[
              if (progress != null) const SizedBox(height: 4),
              Text(
                '$code',
                style: const TextStyle(fontSize: 8, color: Colors.white38),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

@Preview(name: 'CardImage', size: Size(200, 280), brightness: Brightness.dark)
Widget previewCardImage() =>
    const CardImage(code: 89631139, width: 180, height: 256);
