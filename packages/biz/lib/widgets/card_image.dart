import 'dart:async';
import 'dart:ui' as ui;

import 'package:biz/card_image_loader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

/// 统一卡片图片组件（Flutter 侧：检视面板、选卡弹窗等）。
///
/// 图片的磁盘/网络缓存由 [CacheManager]（flutter_cache_manager）处理，
/// 解码后的内存缓存交给 Flutter [ImageCache]；与 Flame 侧 CardComponent
/// 通过同一个 [CardImageLoader.provider] 共享缓存 key。
///
/// 单次网络/解码失败时按 [CardImageLoader.retryDelays] 退避重试：
/// 先 evict 失败的 provider 再重建 [Image]，不会一直卡在占位块上。
class CardImage extends StatefulWidget {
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

  @override
  State<CardImage> createState() => _CardImageState();
}

class _CardImageState extends State<CardImage> {
  int _attempt = 0;
  bool _retryScheduled = false;
  int _generation = 0;
  Timer? _retryTimer;

  @override
  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
    super.dispose();
  }

  int _decodeWidth(double displayWidth) =>
      (displayWidth * 2).round().clamp(256, 1024);

  @override
  void didUpdateWidget(covariant CardImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        _decodeWidth(oldWidget.width) != _decodeWidth(widget.width)) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _generation++;
      _attempt = 0;
      _retryScheduled = false;
    }
  }

  void _scheduleRetry(ImageProvider provider) {
    if (_retryScheduled || _attempt >= CardImageLoader.retryDelays.length) {
      return;
    }
    _retryScheduled = true;
    final attempt = _attempt;
    final generation = _generation;
    final delay = CardImageLoader
        .retryDelays[attempt.clamp(0, CardImageLoader.retryDelays.length - 1)];
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      unawaited(() async {
        if (!mounted || generation != _generation || attempt != _attempt) {
          return;
        }
        _retryScheduled = false;
        try {
          await provider.evict();
        } catch (_) {
          // evict 失败也继续重建：新建 provider 仍会重新走缓存/网络。
        }
        if (!mounted || generation != _generation || attempt != _attempt) {
          return;
        }
        setState(() => _attempt = attempt + 1);
      }());
    });
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.code;
    final w = widget.width;
    final h = widget.height;
    if (code <= 0) {
      return const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: Color(0xFF8B9BB4),
          size: 40,
        ),
      );
    }
    final urls = CardImageLoader.I.urlsFor(code);
    // 每次失败重试轮换到下一个候选图源（主源→备用源→…）。
    final url = urls.isEmpty ? '' : urls[_attempt % urls.length];
    final provider = url.isEmpty
        ? null
        : CardImageLoader.I.providerForUrl(url, targetWidth: _decodeWidth(w));

    Widget content;
    if (provider == null || url.isEmpty) {
      content = _placeholder();
    } else {
      content = Image(
        key: ValueKey('card-image-$code-${_decodeWidth(w)}-$_attempt'),
        image: provider,
        width: w,
        height: h,
        fit: widget.fit,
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
        errorBuilder: (context, error, stackTrace) {
          _scheduleRetry(provider);
          return _placeholder();
        },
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
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (progress != null)
                SizedBox(
                  width: widget.width * 0.3,
                  height: widget.width * 0.3,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 2,
                    color: Colors.white54,
                  ),
                ),
              if (widget.showCodeFallback) ...[
                if (progress != null) const SizedBox(height: 4),
                Text(
                  '${widget.code}',
                  style: const TextStyle(fontSize: 8, color: Colors.white38),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

@Preview(name: 'CardImage', size: Size(200, 280), brightness: Brightness.dark)
Widget previewCardImage() =>
    const CardImage(code: 89631139, width: 180, height: 256);
