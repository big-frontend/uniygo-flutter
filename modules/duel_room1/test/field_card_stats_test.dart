import 'dart:ui' as ui;

import 'package:biz/duel/states/field_card.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_MZONE,
        POS_DEFENSE,
        POS_FACEDOWN,
        POS_FACEUP_ATTACK;
import 'package:duel_room1/field/components/card/card_badge.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/zone/zone_grid_component.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('表侧怪兽映射攻守、星级、指示物总数与超量素材数', () {
    final card = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      card,
      const FieldCard(
        code: 89631139,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 0,
        position: POS_FACEUP_ATTACK,
        level: 8,
        attack: 3000,
        baseAttack: 2500,
        defense: 2500,
        baseDefense: 2500,
        overlayCount: 2,
        counters: {0x1: 3, 0x2: 1},
      ),
      isMonster: true,
    );
    expect(card.showStats, isTrue);
    expect(card.level, 8);
    expect(card.attackValue, 3000);
    expect(card.baseAttack, 2500);
    expect(card.defenseValue, 2500);
    expect(card.baseDefense, 2500);
    expect(card.counterTotal, 4);
    expect(card.count, 2);
    expect(card.rotated, isFalse);
  });

  test('超量阶级、连接值、灵摆刻度映射', () {
    final xyz = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      xyz,
      const FieldCard(
        code: 84013237,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 5,
        position: POS_FACEUP_ATTACK,
        rank: 4,
        attack: 2500,
        defense: 2000,
      ),
      isMonster: true,
    );
    expect(xyz.rank, 4);
    expect(xyz.level, isNull);
    expect(xyz.linkValue, isNull);

    final link = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      link,
      const FieldCard(
        code: 41739381,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 6,
        position: POS_FACEUP_ATTACK,
        link: 1,
        attack: 500,
      ),
      isMonster: true,
    );
    expect(link.linkValue, 1);
    expect(link.rank, isNull);

    final pend = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      pend,
      const FieldCard(
        code: 16178681,
        controller: 1,
        zone: CARD_ZONE_MZONE,
        sequence: 1,
        position: POS_FACEUP_ATTACK,
        level: 7,
        attack: 2100,
        defense: 2400,
        lscale: 3,
        rscale: 5,
      ),
      isMonster: true,
    );
    expect(pend.lscale, 3);
    expect(pend.rscale, 5);
  });

  test('里侧守备怪兽：隐藏攻守星级，卡体横置', () {
    final card = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      card,
      const FieldCard(
        code: 89631139,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 0,
        position: POS_FACEDOWN | POS_DEFENSE,
        level: 8,
        attack: 3000,
        defense: 2500,
      ),
      isMonster: true,
    );
    expect(card.showStats, isFalse);
    expect(card.rotated, isTrue);
    expect(card.counterTotal, 0);
    expect(card.count, isNull);
  });

  testWidgets('表侧怪兽角标渲染：星级 / 攻守 / 指示物 / 素材数不抛异常', (tester) async {
    final card = CardComponent(width: 66, height: 94)
      ..setBodyVisible(true);
    ZoneGridComponent.applyFieldCardToCard(
      card,
      const FieldCard(
        code: 89631139,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 0,
        position: POS_FACEUP_ATTACK,
        level: 8,
        attack: 3000,
        defense: 2500,
        overlayCount: 2,
        counters: {0x1: 3, 0x2: 1},
      ),
      isMonster: true,
    );
    final badge = CardBadge(owner: card, width: 66, height: 94);
    final recorder = ui.PictureRecorder();
    badge.render(ui.Canvas(recorder));
    recorder.endRecording();
    expect(tester.takeException(), isNull);
  });

  testWidgets('阶级 / LINK / 灵摆刻度 / 攻守修正箭头渲染不抛异常', (tester) async {
    for (final fieldCard in const [
      FieldCard(
        code: 84013237,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 5,
        position: POS_FACEUP_ATTACK,
        rank: 4,
        attack: 2500,
        baseAttack: 2000,
        defense: 2000,
      ),
      FieldCard(
        code: 41739381,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 6,
        position: POS_FACEUP_ATTACK,
        link: 2,
        attack: 1600,
      ),
      FieldCard(
        code: 16178681,
        controller: 1,
        zone: CARD_ZONE_MZONE,
        sequence: 1,
        position: POS_FACEUP_ATTACK,
        level: 7,
        attack: 2100,
        defense: 1800,
        baseDefense: 2400,
        lscale: 3,
        rscale: 5,
      ),
    ]) {
      final card = CardComponent(width: 66, height: 94)
        ..setBodyVisible(true);
      ZoneGridComponent.applyFieldCardToCard(
        card,
        fieldCard,
        isMonster: true,
      );
      final recorder = ui.PictureRecorder();
      CardBadge(
        owner: card,
        width: 66,
        height: 94,
      ).render(ui.Canvas(recorder));
      recorder.endRecording();
    }
    expect(tester.takeException(), isNull);
  });

  test('角标布局：等级/阶级/连接值在右上，攻守合并在底部居中', () async {
    Future<ui.Image> renderCard(FieldCard fieldCard) async {
      final card = CardComponent(width: 66, height: 94)
        ..setBodyVisible(true);
      ZoneGridComponent.applyFieldCardToCard(card, fieldCard, isMonster: true);
      final recorder = ui.PictureRecorder();
      CardBadge(owner: card, width: 66, height: 94).render(
        ui.Canvas(recorder),
      );
      return recorder.endRecording().toImage(66, 94);
    }

    Future<List<int>> rgbaOf(ui.Image image) async {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data!.buffer.asUint8List().toList();
    }

    bool hasPixel(List<int> rgba, int x0, int y0, int x1, int y1,
        bool Function(int r, int g, int b) test) {
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          final i = (y * 66 + x) * 4;
          if (test(rgba[i], rgba[i + 1], rgba[i + 2])) return true;
        }
      }
      return false;
    }

    // 等级 8：右上角金色像素；底部中段上下两半分别有攻(粉)守(青)像素。
    final levelRgba = await rgbaOf(
      await renderCard(
        const FieldCard(
          code: 89631139,
          controller: 0,
          zone: CARD_ZONE_MZONE,
          sequence: 0,
          position: POS_FACEUP_ATTACK,
          level: 8,
          attack: 3000,
          defense: 2500,
        ),
      ),
    );
    expect(
      hasPixel(levelRgba, 40, 0, 66, 16, (r, g, b) => r > 200 && g > 180 && b < 170),
      isTrue,
      reason: '星级徽标应在右上角（金色）',
    );
    expect(
      hasPixel(levelRgba, 0, 94 - 18, 66, 94, (r, g, b) => r > 220 && g < 160),
      isTrue,
      reason: '攻击力数值应在卡片底部（粉色）',
    );
    expect(
      hasPixel(levelRgba, 0, 94 - 18, 66, 94, (r, g, b) => r < 120 && g > 200 && b > 220),
      isTrue,
      reason: '守备力数值应在卡片底部（青色）',
    );
    expect(
      hasPixel(levelRgba, 0, 0, 66, 20, (r, g, b) => r < 120 && g > 200 && b > 220),
      isFalse,
      reason: '上半区不应再出现独立守备力徽标',
    );
  });

  test('魔陷卡不显示攻守星级，但保留指示物', () {
    final card = CardComponent(width: 66, height: 94);
    ZoneGridComponent.applyFieldCardToCard(
      card,
      const FieldCard(
        code: 70781052,
        controller: 0,
        zone: CARD_ZONE_MZONE,
        sequence: 1,
        position: POS_FACEUP_ATTACK,
        counters: {0x1: 2},
      ),
      isMonster: false,
    );
    expect(card.showStats, isFalse);
    expect(card.rotated, isFalse);
    expect(card.counterTotal, 2);
  });
}
