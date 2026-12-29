import 'package:duel_room3/util/invite/qr_scan_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(void Function(String?) onDone) => MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async =>
                onDone(await showRoomQrScanDialog(ctx, cameraSupported: false)),
            child: const Text('scan'),
          ),
        ),
      ),
    ),
  );

  testWidgets('相册取消或无二维码时仍能重试，成功返回邀请', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var count = 0;
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => RoomQrScanDialog(
                    cameraSupported: false,
                    pickImage: () async {
                      if (++count == 1) return null;
                      if (count == 2) throw const FormatException();
                      return 'uniygo://duel?room=123';
                    },
                  ),
                );
              },
              child: const Text('scan'),
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('从相册识别'));
      await tester.pumpAndSettle();
      if (i == 1) expect(find.textContaining('未识别'), findsOneWidget);
    }
    expect(result, 'uniygo://duel?room=123');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('桌面/Web（无相机）：粘贴邀请码后原样返回', (tester) async {
    String? scanned;
    await tester.pumpWidget(host((value) => scanned = value));

    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
    expect(find.text('扫码加入房间'), findsOneWidget);
    expect(find.text('粘贴邀请链接或房间号'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('qr-scan-input')),
      'uniygo://duel?room=462890',
    );
    await tester.tap(find.byKey(const ValueKey('qr-scan-submit')));
    await tester.pumpAndSettle();

    expect(scanned, 'uniygo://duel?room=462890');
    expect(find.text('扫码加入房间'), findsNothing);
  });

  testWidgets('横屏手动加入时，键盘上方仍可滚动并提交', (tester) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? scanned;
    await tester.pumpWidget(host((value) => scanned = value));
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    await tester.enterText(
      find.byKey(const ValueKey('qr-scan-input')),
      '462890',
    );
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('qr-scan-submit'));
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(scanned, '462890');
    expect(tester.takeException(), isNull);
  });

  testWidgets('空白输入不返回', (tester) async {
    String? scanned;
    await tester.pumpWidget(host((value) => scanned = value));
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('qr-scan-submit')));
    await tester.pumpAndSettle();

    expect(scanned, isNull);
    expect(find.text('扫码加入房间'), findsOneWidget);
  });

  testWidgets('关闭不返回结果', (tester) async {
    String? scanned;
    await tester.pumpWidget(host((value) => scanned = value));
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('qr-scan-close')));
    await tester.pumpAndSettle();

    expect(scanned, isNull);
  });

  test('平台能力：移动端取景，桌面与 Web 走粘贴', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(isRoomQrScanCameraSupported, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(isRoomQrScanCameraSupported, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(isRoomQrScanCameraSupported, isFalse);
    debugDefaultTargetPlatformOverride = null;
  });
}
