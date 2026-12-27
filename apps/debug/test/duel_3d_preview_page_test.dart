import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:flutter/services.dart';
import 'package:biz/service_providers.dart';
import 'package:duelink/duelink.dart' show IDuelService, RoomInDuel;
import 'package:resource_data/ygo_data.dart';
import 'package:debug/duel_3d_preview_page.dart';
import 'package:duel_room3/field/duel_3d_game.dart';
import 'package:duel_room3/field/components/card/card_badge.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cards extends Fake implements ICardService {
  @override
  Future<CardInfo?> getCard(int code) async => null;
  @override
  String getCardImageUrl(int code) => '';
}

class _Decks extends Fake implements IDeckService {}

class _Banlists extends Fake implements IBanlistService {}

class _Room extends DuelRoomNotifier {
  @override
  DuelRoomState build() =>
      const DuelRoomState(stage: RoomInDuel(isFirstTurn: true));
}

class _Duel extends Fake implements IDuelService {}

void main() {
  testWidgets('3D 预览 M1 角标切换、复位及攻击时不显示额外面板', (tester) async {
    SharedPreferences.setMockInitialValues({});
    // 测试宿主无法装载其他模块的 Metal 着色器。仅隔离非 Flame 的 shaderbundle，
    // 其余资源与实际的 flame_3d 渲染、拾取和角标贴图均走原路径。
    const codec = StandardMessageCodec();
    const manifestKey = 'AssetManifest.bin';
    final manifest =
        codec.decodeMessage(await rootBundle.load(manifestKey)) as Map;
    manifest.removeWhere(
      (key, _) =>
          key.toString().startsWith('packages/flutter_scene/') &&
          key.toString().endsWith('.shaderbundle'),
    );
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (message) async {
        if (message != null &&
            String.fromCharCodes(
                  message.buffer.asUint8List(
                    message.offsetInBytes,
                    message.lengthInBytes,
                  ),
                ) ==
                manifestKey) {
          return codec.encodeMessage(manifest);
        }
        return tester.binding.defaultBinaryMessenger.delegate.send(
          'flutter/assets',
          message,
        );
      },
    );
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          duelRoomProvider.overrideWith(_Room.new),
          duelServiceProvider.overrideWithValue(_Duel()),
          dataServiceProvider.overrideWithValue(
            YgoDataService(
              cardService: _Cards(),
              deckService: _Decks(),
              banlistService: _Banlists(),
            ),
          ),
        ],
        child: const MaterialApp(home: Duel3DPreviewPage()),
      ),
    );
    for (var i = 0; i < 100 && find.text('全部展示').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(
      find.text('全部展示'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((v) => v.data)
          .take(12)
          .join('|'),
    );
    final game = tester
        .widget<RiverpodAwareGameWidget<Duel3DGame>>(
          find.byType(RiverpodAwareGameWidget<Duel3DGame>),
        )
        .game!;
    final card = game.zoneGrid.at('0_4_0')!;
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    // 等待初始入场缩放结束，再记录各个锚点的世界坐标。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tap('全部展示');
    expect(card.visibleKind, '阶4');
    expect(card.visibleStatsLabel, '3500↑/2000↓');
    expect(card.visibleScales, '3/8');
    expect(card.alert, isTrue);
    expect(card.chainSequence, 2);
    expect(card.count, 2);
    expect(card.counters, {1: 2, 2: 1});
    final badges = card.descendants().whereType<CardBadge>().toList();
    expect(badges, hasLength(7));
    final dot = badges.last;
    expect(dot.position.y, closeTo(CardBadge.alertY, 1e-6));
    final kind = badges.singleWhere(
      (b) => b.position.y < .006 && b.position.x > 0,
    );
    expect(dot.position.y, greaterThan(kind.position.y));
    expect((dot.position.x - kind.position.x).abs(), lessThan(.13));
    expect((dot.position.z - kind.position.z).abs(), lessThan(.06));
    final anchors = [
      for (final badge in badges) badge.worldTransformMatrix.getTranslation(),
    ];
    void checkAnchors() {
      for (var i = 0; i < badges.length; i++) {
        expect(
          badges[i].worldTransformMatrix.getTranslation().distanceTo(
            anchors[i],
          ),
          lessThan(.0001),
          reason: '角标 $i 不应随横置偏移',
        );
      }
    }

    await tap('守备');
    checkAnchors();
    await tester.pump(const Duration(milliseconds: 400));
    expect(card.rotation.y.abs(), greaterThan(.6));
    checkAnchors();
    expect(card.visibleStatsLabel, '3500↑/2000↓');
    await tap('里侧');
    checkAnchors();
    expect(card.visibleKind, isNull);
    expect(card.chainBadgeVisible, isTrue);
    expect(card.alert, isTrue);
    expect(card.count, 2);
    await tap('攻击');
    await tester.pump(const Duration(milliseconds: 400));
    checkAnchors();
    await tap('LINK3');
    expect(card.visibleKind, 'LINK3');
    await tap('攻↓ 守↑');
    expect(card.visibleStatsLabel, '2500↓/3000↑');
    await tap('翻面');
    expect(card.visibleStatsLabel, isNull);
    expect(card.visibleKind, isNull);
    expect(card.visibleScales, isNull);
    await tap('翻面');
    expect(card.visibleKind, 'LINK3');
    expect(card.visibleScales, '3/8');
    await tap('素材 2');
    expect(card.count, 3);
    await tap('CL 2');
    expect(card.chainSequence, 3);
    await tap('复位');
    expect(card.visibleKind, '★8');
    expect(card.visibleStatsLabel, '3000/2500');
    expect(card.visibleScales, isNull);
    expect(card.chainSequence, isNull);
    expect(card.alert, isFalse);
    expect(card.count, isNull);
    expect(card.counters, isEmpty);
    final battle = game.battleVfx;
    battle.sync(
      const DuelAttackState(),
      const DuelAttackState(
        attackEventId: 1,
        lastAttackFrom: '0_4_0',
        lastAttackTo: '1_4_0',
        battlePresentation: BattlePresentation(
          attackerZoneKey: '0_4_0',
          defenderZoneKey: '1_4_0',
          attackerName: '攻方',
          defenderName: '守方',
          attackerAttack: 3000,
          defenderDefense: 2000,
        ),
      ),
      const DuelBoardState(),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(battle.children, isEmpty);
    battle.sync(
      const DuelAttackState(attackEventId: 1),
      const DuelAttackState(
        attackEventId: 2,
        lastAttackFrom: '0_4_0',
        battlePresentation: BattlePresentation(
          attackerZoneKey: '0_4_0',
          defenderZoneKey: null,
          attackerName: '攻方',
          defenderName: null,
          attackerAttack: 3000,
        ),
      ),
      const DuelBoardState(),
    );
    expect(battle.children, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }, skip: !const bool.fromEnvironment('R3_GPU_TEST'));
}
