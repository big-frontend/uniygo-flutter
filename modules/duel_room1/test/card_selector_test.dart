import 'package:biz/widgets/card_image.dart';
import 'package:duel_room1/field/widgets/selector/card_selector.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duelink/duelink.dart'
    show CARD_ZONE_DECK, CARD_ZONE_GRAVE, CARD_ZONE_MZONE;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:ui' show Tristate;
import 'package:biz/duel/states/select/select_prompt.dart';

void main() {
  testWidgets('手机横屏十张候选卡的确认按钮保持宽扁且能点击', (tester) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DuelRoomViewport(
            child: CardSelector(
              select: CardPrompt(
                min: 1,
                max: 1,
                options: List.filled(
                  10,
                  const SelectOption(
                    code: 0,
                    controller: 0,
                    zone: CARD_ZONE_DECK,
                  ),
                ),
              ),
              myController: 0,
              onSelect: (_) {},
              onCancel: () {},
              onInspectCard: (_) {},
            ),
          ),
        ),
      ),
    );
    final button = find.byType(ElevatedButton);
    expect(button.hitTestable(), findsOneWidget);
    final rect = tester.getRect(button);
    expect(rect.width, greaterThanOrEqualTo(76));
    expect(rect.bottom, lessThan(390));
    expect(
      tester
          .getSize(find.descendant(of: button, matching: find.byType(Material)))
          .height,
      lessThanOrEqualTo(36),
    );
  });

  testWidgets('选卡弹窗显示每张卡的来源区域徽标', (tester) async {
    final select = CardPrompt(
      // 选择发起方：己方
      min: 1,
      max: 1,
      options: const [
        // 己方墓地
        SelectOption(code: 0, controller: 0, zone: CARD_ZONE_GRAVE),
        // 对方卡组
        SelectOption(code: 0, controller: 1, zone: CARD_ZONE_DECK),
        // 己方场上（怪兽区）
        SelectOption(code: 0, controller: 0, zone: CARD_ZONE_MZONE),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: select,
            myController: 0,
            onSelect: (_) {},
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('墓地'), findsOneWidget);
    expect(find.text('对方卡组'), findsOneWidget);
    expect(find.text('怪兽区'), findsOneWidget);
  });

  testWidgets('效果选项（OptionPrompt）不显示来源徽标', (tester) async {
    final select = OptionPrompt(
      options: const [
        SelectOption(code: 0, zone: CARD_ZONE_GRAVE, label: '选项一'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: select,
            myController: 0,
            onSelect: (_) {},
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('墓地'), findsNothing);
  });

  testWidgets('20 张卡按 layout spec 列数铺满网格且卡图保持 59:86', (tester) async {
    const size = Size(1280, 800);
    final spec = DuelRoomLayoutSpec.fixed;
    final select = CardPrompt(
      min: 1,
      max: 20,
      options: List.generate(20, (index) => SelectOption(code: index + 1)),
    );

    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(() {
      tester.view
        ..resetPhysicalSize()
        ..resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DuelRoomLayout(
            spec: spec,
            child: CardSelector(
              select: select,
              myController: 0,
              onSelect: (_) {},
              onCancel: () {},
              onInspectCard: (_) {},
            ),
          ),
        ),
      ),
    );

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, spec.gridColumns);
    expect(delegate.childAspectRatio, closeTo(59 / 86, 0.001));
    final cardImage = find.byType(CardImage).first;
    final aspectRatio = find.ancestor(
      of: cardImage,
      matching: find.byType(AspectRatio),
    );
    expect(aspectRatio, findsOneWidget);
    expect(
      tester.widget<AspectRatio>(aspectRatio).aspectRatio,
      closeTo(59 / 86, 0.001),
    );
    final imageSize = tester.getSize(cardImage);
    expect(imageSize.width / imageSize.height, closeTo(59 / 86, 0.001));
    expect(tester.getSize(aspectRatio), imageSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets('长效果选项不横向溢出且仍可选择', (tester) async {
    final selected = <int>[];
    final select = OptionPrompt(
      options: const [
        SelectOption(
          code: 0,
          label: '这是一个非常长的效果选项说明，用于验证狭窄窗口中不会横向溢出并且仍然可以点击选择',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: select,
            myController: 0,
            onSelect: selected.addAll,
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );

    await tester.tap(find.textContaining('这是一个非常长'));
    await tester.pump();
    await tester.tap(find.text('确认'));
    expect(selected, [0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('同 generation 补全 label 时保留勾选，新 generation 重置', (tester) async {
    late StateSetter update;
    // generation 是作答槽位元数据（SelectState.generation），由 dispatch 传参，
    // 不再挂在题面上。
    var generation = 7;
    var select = const CardPrompt(options: [SelectOption(code: 1)]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return CardSelector(
                select: select,
                generation: generation,
                myController: 0,
                onSelect: (_) {},
                onCancel: () {},
                onInspectCard: (_) {},
              );
            },
          ),
        ),
      ),
    );
    final option = find.byKey(const ValueKey('card-selector-option-0'));
    await tester.tap(option);
    await tester.pump();
    expect(
      tester.getSemantics(option).flagsCollection.isSelected,
      Tristate.isTrue,
    );

    update(() {
      // 同一次作答（generation 不变）里题面内容被补全：保留勾选。
      select = const CardPrompt(
        options: [SelectOption(code: 1, label: '补全名称')],
      );
    });
    await tester.pump();
    expect(
      tester.getSemantics(option).flagsCollection.isSelected,
      Tristate.isTrue,
    );

    update(() {
      // 进入新一次作答（generation 变化）：勾选状态重置。
      select = const CardPrompt(options: [SelectOption(code: 1)]);
      generation = 8;
    });
    await tester.pump();
    expect(
      tester.getSemantics(option).flagsCollection.isSelected,
      Tristate.isFalse,
    );
  });

  testWidgets('连锁多选默认关闭：多选项点一个立即回包，无确认按钮', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: const ChainPrompt(
              min: 0,
              options: [
                SelectOption(code: 0, controller: 0, zone: CARD_ZONE_GRAVE),
                SelectOption(
                  code: 0,
                  controller: 0,
                  zone: CARD_ZONE_GRAVE,
                  sequence: 1,
                ),
              ],
            ),
            cancelable: true,
            myController: 0,
            onSelect: selected.addAll,
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('选择要发动的连锁'), findsOneWidget);
    expect(find.text('确认'), findsNothing);
    expect(find.text('不连锁'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-selector-option-1')));
    expect(selected, [1]);
  });

  testWidgets('开启连锁多选：按发动顺序勾选后确认', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: const ChainPrompt(
              min: 0,
              options: [
                SelectOption(code: 0, controller: 0, zone: CARD_ZONE_GRAVE),
                SelectOption(
                  code: 0,
                  controller: 0,
                  zone: CARD_ZONE_GRAVE,
                  sequence: 1,
                ),
              ],
            ),
            cancelable: true,
            chainMultiSelect: true,
            myController: 0,
            onSelect: selected.addAll,
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );
    expect(find.textContaining('按发动顺序选择连锁'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('card-selector-option-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('card-selector-option-0')));
    await tester.pump();
    expect(selected, isEmpty);
    await tester.tap(find.text('确认'));
    expect(selected, [1, 0]);
  });

  testWidgets('卡片选项提供来源选择语义且键盘可激活', (tester) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardSelector(
            select: const CardPrompt(
              min: 0,
              max: 1,
              options: [
                SelectOption(code: 1, zone: CARD_ZONE_GRAVE, label: '测试卡'),
              ],
            ),
            myController: 0,
            onSelect: selected.addAll,
            onCancel: () {},
            onInspectCard: (_) {},
          ),
        ),
      ),
    );
    final option = find.byKey(const ValueKey('card-selector-option-0'));
    final semantics = tester.getSemantics(option);
    expect(semantics.label, contains('测试卡'));
    expect(semantics.label, contains('墓地'));
    expect(semantics.flagsCollection.isButton, isTrue);
    expect(semantics.flagsCollection.isEnabled, Tristate.isTrue);
    expect(semantics.flagsCollection.isSelected, Tristate.isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.tap(find.text('确认'));
    expect(selected, [0]);
  });
}
