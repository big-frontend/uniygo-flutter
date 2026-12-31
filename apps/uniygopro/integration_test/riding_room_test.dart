import 'package:biz/settings/duel_room_renderer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:uniygopro/config/route.dart';

import '../../../modules/duel_room2/test/online_room_test.dart' as riding;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // macOS may request accessibility on the first rendered frame. Keep it
  // enabled from setup so the platform handle predates the test baseline.
  setUpAll(() => binding.platformDispatcher.semanticsEnabledTestValue = true);
  tearDownAll(binding.platformDispatcher.clearSemanticsEnabledTestValue);
  const window = MethodChannel('uniygo/riding-window');
  late bool wasFullScreen;
  setUp(() async {
    wasFullScreen = (await window.invokeMethod<bool>('isFullScreen'))!;
  });
  riding.registerRoomTest(
    route: (args) => buildDuelRoom(args, DuelRoomRenderer.riding),
    checkWindow: (tester, active) async {
      final target = active || wasFullScreen;
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 80));
        if (await window.invokeMethod<bool>('isFullScreen') == target) return;
      }
      fail(active ? '未进入桌面全屏' : '离开 R2 后没有恢复原窗口状态');
    },
  );
}
