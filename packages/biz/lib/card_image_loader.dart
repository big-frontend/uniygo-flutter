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

  /// 备用图源解析器（按顺序）：主源失败/超时后逐个回退。
  final List<String Function(int code)> fallbackUrlResolvers = [];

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

  /// 该卡号的候选图源（主源在前，备用源在后，去重并跳过空串）。
  List<String> urlsFor(int code) {
    if (code <= 0) return const [];
    final urls = <String>[];
    void add(String url) {
      if (url.isNotEmpty && !urls.contains(url)) urls.add(url);
    }

    try {
      add(urlFor(code));
    } catch (_) {
      // 主源解析异常时继续尝试备用源。
    }
    for (final resolver in fallbackUrlResolvers) {
      try {
        add(resolver(code));
      } catch (_) {}
    }
    return urls;
  }

  /// 构造统一的 [ImageProvider]；Flutter Widget 与 Flame 侧使用同一个
  /// Provider key（URL + 尺寸）从而共享 Flutter ImageCache。
  ///
  /// [targetWidth] / [targetHeight] 仅影响解码尺寸，不改变磁盘缓存。
  ImageProvider? provider(int code, {int? targetWidth, int? targetHeight}) {
    return providerForUrl(
      urlFor(code),
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
  }

  /// 用指定 URL 构造 [ImageProvider]（多图源回退时使用）。
  ImageProvider? providerForUrl(
    String url, {
    int? targetWidth,
    int? targetHeight,
  }) {
    if (url.isEmpty) return null;
    final base = CachedNetworkImageProvider(url, cacheManager: _cacheManager);
    if (targetWidth == null && targetHeight == null) return base;
    return ResizeImage.resizeIfNeeded(targetWidth, targetHeight, base);
  }

  /// 单次加载失败后的退避重试间隔：r1 2D 卡面 / r3 3D 卡面 / Flutter
  /// 卡图组件共用同一套节奏，避免三处各自漂移。
  static const List<Duration> retryDelays = [
    Duration(milliseconds: 250),
    Duration(milliseconds: 800),
    Duration(seconds: 2),
  ];

  /// 带退避重试的加载任务：失败（返回 null 或抛异常）后按 [delays] 依次
  /// 等待再试；[isCancelled] 为真时立刻放弃。全部失败返回 null。
  ///
  /// 仅负责节奏，不缓存结果；调用方仍需自行 dispose 返回的克隆。
  static Future<T?> retry<T>(
    Future<T?> Function() task, {
    List<Duration> delays = retryDelays,
    bool Function()? isCancelled,
  }) async {
    for (var attempt = 0; ; attempt++) {
      T? result;
      try {
        result = await task();
      } catch (_) {
        result = null;
      }
      if (isCancelled?.call() ?? false) return null;
      if (result != null) return result;
      if (attempt >= delays.length) return null;
      await Future<void>.delayed(delays[attempt]);
      if (isCancelled?.call() ?? false) return null;
    }
  }

  /// 带退避重试的卡图加载（见 [retry]）。供 2D/3D 卡面组件直接使用。
  Future<ui.Image?> loadWithRetry(
    int code, {
    int? targetWidth,
    int? targetHeight,
    bool Function()? isCancelled,
  }) {
    // URL 未配置/无效是确定性失败，重试没有意义（还会在 widget 测试里
    // 留下无主的 250ms 定时器）。
    if (urlsFor(code).isEmpty) return Future<ui.Image?>.value(null);
    return retry(
      () => load(code, targetWidth: targetWidth, targetHeight: targetHeight),
      isCancelled: isCancelled,
    );
  }

  /// 异步加载卡图并返回一个由调用方独占的 `ui.Image` 克隆。
  ///
  /// 缓存命中时通常只经历一次 ImageStream 回调；未命中时由
  /// CachedNetworkImageProvider + CacheManager 负责网络/磁盘加载。
  /// 返回 null 表示 URL 无效或加载失败；调用方必须在用完后 dispose。
  Future<ui.Image?> load(
    int code, {
    int? targetWidth,
    int? targetHeight,
  }) async {
    for (final url in urlsFor(code)) {
      final imageProvider = providerForUrl(
        url,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      if (imageProvider == null) continue;
      ui.Image? image;
      try {
        image = await _loadProvider(
          imageProvider,
        ).timeout(candidateTimeout, onTimeout: () => null);
      } catch (_) {
        image = null;
      }
      if (image != null) return image;
    }
    return null;
  }

  /// 单个候选源的最长等待时间；主源挂起（连得上但不回包）时及时切备用源。
  static const Duration candidateTimeout = Duration(seconds: 6);

  Future<ui.Image?> _loadProvider(ImageProvider imageProvider) {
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
