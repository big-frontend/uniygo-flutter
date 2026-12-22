import 'dart:async';
import 'dart:math';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// HTTP 下载层重试：[FileService] 的包装实现。
///
/// 对卡图这类幂等 GET 请求，在真正失败前先按退避节奏重试瞬时错误：
/// - 网络异常/超时；
/// - HTTP 408 / 429 / 5xx。
///
/// 404/403 等确定性错误不重试，直接返回给上层（由多图源回退或占位兜底）。
/// 每次重试带 0~jitter 的随机抖动，避免多个卡图在同一时刻齐发重试。
class RetryingFileService extends FileService {
  RetryingFileService({
    FileService? inner,
    this.maxAttempts = 3,
    this.delays = const [
      Duration(milliseconds: 300),
      Duration(milliseconds: 1000),
      Duration(milliseconds: 3000),
    ],
    this.jitter = const Duration(milliseconds: 200),
    this.requestTimeout = const Duration(seconds: 8),
    Random? random,
    Future<void> Function(Duration duration)? delay,
  }) : _inner = inner ?? HttpFileService(),
       _random = random ?? Random(),
       _delay = delay ?? ((duration) => Future<void>.delayed(duration));

  final FileService _inner;

  /// 总尝试次数（含首次请求）；小于 1 时按 1 处理。
  final int maxAttempts;

  /// 每次失败后的基础退避时长；超过列表长度沿用最后一项。
  final List<Duration> delays;

  /// 额外随机抖动上限；为 0 时退避时长确定。
  final Duration jitter;

  /// 单次请求等待响应头的超时时间；超时按可重试异常处理。
  final Duration requestTimeout;

  final Random _random;
  final Future<void> Function(Duration duration) _delay;

  @override
  int get concurrentFetches => _inner.concurrentFetches;

  @override
  set concurrentFetches(int value) => _inner.concurrentFetches = value;

  /// 是否属于值得重试的瞬时 HTTP 状态码。
  static bool isTransientStatus(int status) =>
      status == 408 || status == 429 || (status >= 500 && status <= 599);

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final attempts = maxAttempts < 1 ? 1 : maxAttempts;
    for (var attempt = 0; ; attempt++) {
      final isLast = attempt >= attempts - 1;
      try {
        final response = await _inner
            .get(url, headers: headers)
            .timeout(requestTimeout);
        if (!isTransientStatus(response.statusCode) || isLast) {
          return response;
        }
        // 丢弃本次瞬时错误响应体，释放连接后再重试。
        unawaited(response.content.drain<void>().then((_) {}, onError: (_) {}));
      } catch (_) {
        if (isLast) rethrow;
      }
      await _delay(_backoffFor(attempt));
    }
  }

  Duration _backoffFor(int attempt) {
    final base = delays.isEmpty
        ? Duration.zero
        : delays[attempt.clamp(0, delays.length - 1)];
    final jitterMs = jitter.inMilliseconds;
    if (jitterMs <= 0) return base;
    return base + Duration(milliseconds: _random.nextInt(jitterMs + 1));
  }
}
