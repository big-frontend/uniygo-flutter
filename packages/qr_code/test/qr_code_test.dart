import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/qr_code.dart';

void main() {
  group('QrCodeEncoder', () {
    test('编码出有效模块矩阵并包含定位图案', () {
      const encoder = DefaultQrCodeEncoder();
      final matrix = encoder.encode('uniygo://duel?room=462890');
      expect(matrix.moduleCount, greaterThanOrEqualTo(21));
      expect(matrix.modules, hasLength(matrix.moduleCount));
      // 左上角定位图案：7×7 外框为深色、中心为深色。
      expect(matrix.isDark(0, 0), isTrue);
      expect(matrix.isDark(0, 6), isTrue);
      expect(matrix.isDark(3, 3), isTrue);
      // 同一内容编码结果稳定。
      final again = encoder.encode('uniygo://duel?room=462890');
      expect(again.moduleCount, matrix.moduleCount);
      expect(again.modules, matrix.modules);
    });

    test('空内容抛参数错误', () {
      expect(
        () => const DefaultQrCodeEncoder().encode(''),
        throwsArgumentError,
      );
    });
  });

  group('QrCodeScanner', () {
    test('平台相机能力：移动端支持，桌面不支持', () {
      const scanner = MobileQrCodeScanner();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(scanner.isCameraSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(scanner.isCameraSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(scanner.isCameraSupported, isFalse);
      debugDefaultTargetPlatformOverride = null;
    });
  });
}
