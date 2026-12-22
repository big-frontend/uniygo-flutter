import 'package:biz/card_image_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fastDelays = [
    Duration(milliseconds: 1),
    Duration(milliseconds: 2),
    Duration(milliseconds: 3),
  ];

  test('retry：失败后按退避重试直到成功', () async {
    var calls = 0;
    final result = await CardImageLoader.retry<String>(() async {
      calls++;
      if (calls < 3) return null;
      return 'ok';
    }, delays: fastDelays);
    expect(result, 'ok');
    expect(calls, 3);
  });

  test('retry：抛异常也算失败，重试后成功', () async {
    var calls = 0;
    final result = await CardImageLoader.retry<int>(() async {
      calls++;
      if (calls == 1) throw StateError('network hiccup');
      return 42;
    }, delays: fastDelays);
    expect(result, 42);
    expect(calls, 2);
  });

  test('retry：重试次数用完返回 null（首次 + 每个间隔各一次）', () async {
    var calls = 0;
    final result = await CardImageLoader.retry<String>(() async {
      calls++;
      return null;
    }, delays: fastDelays);
    expect(result, isNull);
    expect(calls, fastDelays.length + 1);
  });

  test('retry：取消后立刻停手，不再继续重试', () async {
    var calls = 0;
    var cancelled = false;
    final result = await CardImageLoader.retry<String>(
      () async {
        calls++;
        cancelled = true;
        return null;
      },
      delays: fastDelays,
      isCancelled: () => cancelled,
    );
    expect(result, isNull);
    expect(calls, 1);
  });

  test('共用退避间隔：250ms / 800ms / 2s', () {
    expect(CardImageLoader.retryDelays, const [
      Duration(milliseconds: 250),
      Duration(milliseconds: 800),
      Duration(seconds: 2),
    ]);
  });

  group('多图源回退', () {
    tearDown(() {
      CardImageLoader.I.urlResolver = null;
      CardImageLoader.I.fallbackUrlResolvers.clear();
    });

    test('urlsFor：主源在前、备用源去重并跳过空串', () {
      CardImageLoader.I.urlResolver = (code) =>
          'https://primary.example/pics/$code.jpg';
      CardImageLoader.I.fallbackUrlResolvers.addAll([
        (code) => '',
        (code) => 'https://fallback1.example/pics/$code.jpg',
        (code) => 'https://primary.example/pics/$code.jpg',
        (code) => 'https://fallback2.example/pics/$code.jpg',
      ]);
      expect(CardImageLoader.I.urlsFor(82732705), const [
        'https://primary.example/pics/82732705.jpg',
        'https://fallback1.example/pics/82732705.jpg',
        'https://fallback2.example/pics/82732705.jpg',
      ]);
      expect(CardImageLoader.I.urlsFor(0), isEmpty);
    });

    test('主源为空时仍保留备用源；providerForUrl 对空串返回 null', () {
      CardImageLoader.I.urlResolver = (_) => '';
      CardImageLoader.I.fallbackUrlResolvers.add(
        (code) => 'https://fallback.example/pics/$code.jpg',
      );
      expect(CardImageLoader.I.urlsFor(36584821), [
        'https://fallback.example/pics/36584821.jpg',
      ]);
      expect(CardImageLoader.I.providerForUrl(''), isNull);
    });

    test('preload：去重并跳过无效卡号；未配置图源时安全返回', () async {
      final resolved = <int>[];
      CardImageLoader.I.urlResolver = (code) {
        resolved.add(code);
        return '';
      };
      await CardImageLoader.I.preload([
        0,
        -1,
        70095154,
        70095154,
        89631139,
      ], targetWidth: CardImageLoader.fieldDecodeWidth);
      expect(resolved, unorderedEquals([70095154, 89631139]));

      CardImageLoader.I.urlResolver = null;
      await CardImageLoader.I.preload([70095154]);
    });
  });
}
