import 'package:biz/settings/system_ui.dart';
import 'package:deck_hub1/src/deck_theme.dart';
import 'package:deck_hub1/src/widgets/deck_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resource_data/deck_info.dart';

void main() {
  testWidgets('嵌套页面保持沉浸式，离开最后一页恢复系统栏', (tester) async {
    final modes = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
        modes.add(call.arguments as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await applyFullscreenSetting(false);
    await tester.pumpWidget(
      const MaterialApp(
        home: DeckDesignCanvas(
          child: DeckDesignCanvas(child: SizedBox.expand()),
        ),
      ),
    );
    expect(modes.last, SystemUiMode.immersiveSticky.toString());
    await applyFullscreenSetting(false);
    await tester.pumpWidget(
      const MaterialApp(home: DeckDesignCanvas(child: SizedBox.expand())),
    );
    expect(modes.last, SystemUiMode.immersiveSticky.toString());
    await tester.pumpWidget(const SizedBox.shrink());
    expect(modes.last, SystemUiMode.edgeToEdge.toString());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('详情横屏从缺口两侧铺开，仅保留内容内边距，键盘出现后收缩高度', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    tester.view.padding = const FakeViewPadding(
      left: 48,
      right: 32,
      bottom: 20,
    );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: DeckDetailDialog.local(
            deck: DeckInfo(deckName: '测试', isBuiltin: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final stats = tester.getRect(find.byKey(const Key('deck-detail-stats')));
    expect(stats.left, 16);
    expect(stats.right, 844 - 16);
    tester.view.viewInsets = const FakeViewPadding(bottom: 160);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(DeckDesignCanvas)), const Size(844, 230));
    expect(tester.takeException(), isNull);
  });
}
