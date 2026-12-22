import 'dart:async';

import 'package:biz/retrying_file_service.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeResponse implements FileServiceResponse {
  _FakeResponse(this.statusCode);

  @override
  final int statusCode;

  @override
  Stream<List<int>> get content => const Stream.empty();

  @override
  int? get contentLength => 0;

  @override
  String? get eTag => null;

  @override
  String get fileExtension => '.jpg';

  @override
  DateTime get validTill => DateTime(2100);
}

class _FakeFileService extends FileService {
  _FakeFileService(this.results);

  final List<Object> results;
  int calls = 0;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final index = calls < results.length ? calls : results.length - 1;
    calls++;
    final result = results[index];
    if (result is Exception) throw result;
    if (result is Error) throw result;
    return result as FileServiceResponse;
  }
}

void main() {
  test('瞬时 5xx 后重试成功，并按基础退避等待', () async {
    final delays = <Duration>[];
    final inner = _FakeFileService([
      _FakeResponse(503),
      _FakeResponse(500),
      _FakeResponse(200),
    ]);
    final service = RetryingFileService(
      inner: inner,
      delays: const [Duration(milliseconds: 100), Duration(milliseconds: 200)],
      jitter: Duration.zero,
      delay: (duration) async => delays.add(duration),
    );

    final response = await service.get('https://example.test/card.webp');

    expect(response.statusCode, 200);
    expect(inner.calls, 3);
    expect(delays, const [
      Duration(milliseconds: 100),
      Duration(milliseconds: 200),
    ]);
  });

  test('网络异常按次数重试，耗尽后抛出最后一次异常', () async {
    final delays = <Duration>[];
    final inner = _FakeFileService([
      Exception('reset'),
      Exception('timeout'),
      Exception('boom'),
    ]);
    final service = RetryingFileService(
      inner: inner,
      delays: const [Duration(milliseconds: 10)],
      jitter: Duration.zero,
      delay: (duration) async => delays.add(duration),
    );

    await expectLater(
      service.get('https://example.test/card.webp'),
      throwsA(isA<Exception>()),
    );
    expect(inner.calls, 3);
    expect(delays.length, 2);
  });

  test('429 也会重试', () async {
    final inner = _FakeFileService([_FakeResponse(429), _FakeResponse(200)]);
    final service = RetryingFileService(
      inner: inner,
      jitter: Duration.zero,
      delay: (_) async {},
    );

    final response = await service.get('https://example.test/card.webp');
    expect(response.statusCode, 200);
    expect(inner.calls, 2);
  });

  test('404 等确定性错误不重试，直接返回', () async {
    var delayCalls = 0;
    final inner = _FakeFileService([_FakeResponse(404)]);
    final service = RetryingFileService(
      inner: inner,
      jitter: Duration.zero,
      delay: (_) async => delayCalls++,
    );

    final response = await service.get('https://example.test/missing.webp');
    expect(response.statusCode, 404);
    expect(inner.calls, 1);
    expect(delayCalls, 0);
  });

  test('全部 5xx 时返回最后一次响应，供上层走备用图源/占位', () async {
    final inner = _FakeFileService([_FakeResponse(502)]);
    final service = RetryingFileService(
      inner: inner,
      jitter: Duration.zero,
      delay: (_) async {},
    );

    final response = await service.get('https://example.test/card.webp');
    expect(response.statusCode, 502);
    expect(inner.calls, 3);
  });

  test('单次请求超时算可重试异常', () async {
    final inner = _SlowThenOkFileService();
    final service = RetryingFileService(
      inner: inner,
      jitter: Duration.zero,
      requestTimeout: const Duration(milliseconds: 20),
      delay: (_) async {},
    );

    final response = await service.get('https://example.test/card.webp');
    expect(response.statusCode, 200);
    expect(inner.calls, 2);
  });
}

class _SlowThenOkFileService extends FileService {
  int calls = 0;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    calls++;
    if (calls == 1) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return _FakeResponse(200);
  }
}
