import 'dart:ui';

import 'package:duel_room3/field/models/duel_stage.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/models/table_projection.dart';
import 'package:flutter/painting.dart' show MatrixUtils;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('就地连锁提示在手牌上方居中，手机收窄且保留点击高度', () {
    for (final size in [
      const Size(640, 320),
      ...DuelProfile.values.map((p) => p.base),
    ]) {
      final stage = DuelStage.resolve(size);
      final hand = size.height * .18;
      final bar = stage.inlineCommands(hand);
      expect(bar.center.dx, closeTo(size.width / 2, .01));
      expect(bar.bottom, lessThan(size.height - hand * .78));
      expect(bar.height, greaterThanOrEqualTo(78));
      expect(bar.top, greaterThan(0));
      if (stage.profile == DuelProfile.phone) expect(bar.width, 204);
    }
  });

  test('详情图片按可用高度等比收缩，桌面保持原上限', () {
    for (final profile in DuelProfile.values) {
      final stage = DuelStage.resolve(profile.base);
      expect(
        stage.detailImageWidth * 86 / 59 * stage.panelScale,
        lessThanOrEqualTo(stage.detail.height * .36 + .01),
      );
    }
    expect(DuelStage.resolve(DuelProfile.desktop.base).detailImageWidth, 172);
  });
  test('保留桌面横向展开，通过行深增加纵深，卡槽容纳卡面', () {
    expect(Field3DLayout.cellD, greaterThan(1));
    expect(Field3DLayout.monsterRowZ, Field3DLayout.cellD);
    expect(Field3DLayout.spellTrapRowZ, 2 * Field3DLayout.cellD);
    expect(Field3DLayout.cellW, greaterThan(Field3DLayout.cardW));
    expect(Field3DLayout.cellW - Field3DLayout.cardW, lessThan(.35));
  });
  test('三档在各自基准尺寸下按原比例布局，同档翻倍不伸缩单轴', () {
    for (final profile in DuelProfile.values) {
      final stage = DuelStage.resolve(profile.base);
      expect(stage.profile, profile);
      expect(stage.fit, 1);
    }
    final screen = DuelStage.resolve(DuelProfile.desktop.base);
    final large = DuelStage.resolve(DuelProfile.desktop.base * 2);
    for (final region in <Rect Function(DuelStage)>[
      (s) => s.world,
      (s) => s.rail,
      (s) => s.life(true),
      (s) => s.life(false),
      (s) => s.response,
      (s) => s.commands,
      (s) => s.tools,
      (s) => s.drawer(0),
    ]) {
      expect(region(large).size, region(screen).size * 2);
    }
  });

  test('临时侧栏覆盖工具区，打开后牌桌和 LP 不移动', () {
    for (final size in const [
      Size(844, 390),
      Size(1180, 820),
      Size(1920, 1080),
      Size(2560, 1080),
    ]) {
      final closed = DuelStage.resolve(size);
      final open = DuelStage.resolve(size, panelOpen: true);
      expect(open.world, closed.world);
      expect(open.life(true), closed.life(true));
      expect(open.life(false), closed.life(false));
      expect(open.autoLog, isFalse);
    }
  });

  for (final size in const [
    Size(640, 360),
    Size(480, 320),
    Size(1280, 800),
    Size(756, 278),
    Size(667, 320),
    Size(844, 390),
    Size(932, 430),
    Size(960, 540),
    Size(1024, 768),
    Size(1180, 820),
    Size(1280, 720),
    Size(1366, 1024),
    Size(1440, 900),
    Size(1920, 1080),
    Size(2560, 1080),
    Size(3840, 2160),
  ]) {
    test('$size 侧栏切换时场地可拾取，场内 HUD 保持可达', () {
      for (final open in [false, true]) {
        final stage = DuelStage.resolve(size, panelOpen: open);
        final view = stage.world;
        final regions = [
          stage.life(true),
          stage.life(false),
          stage.tools,
          stage.commands,
          stage.rail,
          stage.response,
        ];
        for (final r in regions) {
          expect(stage.play.inflate(.001).contains(r.topLeft), isTrue);
          expect(stage.play.inflate(.001).contains(r.bottomRight), isTrue);
        }
        if (open && stage.canDock) {
          expect(stage.drawer(0).left, stage.play.right);
          expect(stage.drawer(120).bottom, size.height - 120);
        }
        final m = TableProjection.plane(view.size, 0);
        for (final slot in Field3DLayout.buildSlots(0)) {
          final local =
              Offset(slot.center.x, slot.center.z) * TableProjection.unit;
          final projected = MatrixUtils.transformPoint(m, local);
          final center = view.center + projected;
          expect(view.contains(center), isTrue);
          final recovered = MatrixUtils.transformPoint(
            m.clone()..invert(),
            projected,
          );
          expect((local - recovered).distance, lessThan(.001));
        }
      }
    });
  }
}
