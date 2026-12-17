import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// 卡图加载的薄适配层。
///
/// 缓存、下载、重试、解码与实际绘制全部交给现成生态：
/// - **磁盘/HTTP 缓存**：`flutter_cache_manager`（30 天缓存 + LRU 文件淘汰）
/// - **解码后的图片内存缓存**：Flutter `PaintingBinding.instance.imageCache`
/// - **网络加载与 Provider**：`cached_network_image` 的
///   `CachedNetworkImageProvider`
///
/// 本类只负责三件事：
/// 1. 维护 `code → URL` 的 `urlResolver`；
/// 2. 让 Flutter Widget 与 Flame Canvas 共用同一个 [CacheManager] 和
///    [ImageProvider]（因此共享磁盘缓存与 Flutter ImageCache）；
/// 3. 为 Flame 的 `ui.Image` 消费者把 Provider 结果 clone 成调用方自持有
///    的引用。返回的 `ui.Image` 由调用方负责 dispose。
class CardImageLoader {
  static final CardImageLoader I = CardImageLoader._();
  CardImageLoader._();

  /// URL 解析器，由应用启动时注入（通常挂到 ServiceSingleton.dataService）。
  String Function(int code)? urlResolver;

  /// L2 磁盘缓存：卡图 immutable，30 天免重验证；LRU 上限 1 万个对象。
  static final CacheManager _cacheManager = CacheManager(
    Config(
      'ygo_card_images',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 10000,
    ),
  );

  /// 供 Widget 侧与 Flame 侧共用的磁盘缓存实例。
  CacheManager get cacheManager => _cacheManager;

  /// 卡号解析为卡图 URL；未配置或无效时返回空串。
  String urlFor(int code) => urlResolver?.call(code) ?? '';

  /// 构造统一的 [ImageProvider]；Flutter Widget 与 Flame 侧使用同一个
  /// Provider key（URL + 尺寸）从而共享 Flutter ImageCache。
  ///
  /// [targetWidth] / [targetHeight] 仅影响解码尺寸，不改变磁盘缓存。
  ImageProvider? provider(int code, {int? targetWidth, int? targetHeight}) {
    if (code <= 0) return null;
    final url = urlFor(code);
    if (url.isEmpty) return null;
    final base = CachedNetworkImageProvider(url, cacheManager: _cacheManager);
    if (targetWidth == null && targetHeight == null) return base;
    return ResizeImage.resizeIfNeeded(targetWidth, targetHeight, base);
  }

  /// 异步加载卡图并返回一个由调用方独占的 `ui.Image` 克隆。
  ///
  /// 缓存命中时通常只经历一次 ImageStream 回调；未命中时由
  /// CachedNetworkImageProvider + CacheManager 负责网络/磁盘加载。
  /// 返回 null 表示 URL 无效或加载失败；调用方必须在用完后 dispose。
  Future<ui.Image?> load(int code, {int? targetWidth, int? targetHeight}) {
    final imageProvider = provider(
      code,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    if (imageProvider == null) return Future<ui.Image?>.value(null);

    final completer = Completer<ui.Image?>();
    ImageStream? stream;
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (!completer.isCompleted) {
          // ImageCache 可能在监听器返回后回收该帧；先 clone 自持。
          completer.complete(info.image.clone());
        }
        stream?.removeListener(listener);
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!completer.isCompleted) completer.complete(null);
        stream?.removeListener(listener);
      },
    );
    try {
      stream = imageProvider.resolve(ImageConfiguration.empty);
      stream.addListener(listener);
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    }
    return completer.future;
  }
}
