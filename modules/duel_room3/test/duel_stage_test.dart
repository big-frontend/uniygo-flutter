import 'dart:ui';

import 'package:duel_room3/field/components/hand_fan/hand_fan_geometry.dart';
import 'package:duel_room3/field/models/duel_stage.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/models/table_projection.dart';
import 'package:flutter/painting.dart' show MatrixUtils;
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    test('$size 侧栏切换时手牌完整，场地可拾取，场内 HUD 保持可达', () {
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
        for (final self in [true, false]) {
          for (final n in [1, 5, 12]) {
            final fan = HandFanProfile.table(n, self: self);
            expect(fan.cardW / fan.cardH, closeTo(59 / 86, 1e-9));
            for (int i = 0; i < n; i++) {
              final p = Field3DLayout.handFanTarget(i, n, self: self);
              final pose = fan.poseAt(i, n, mirrored: !self);
              final transform = TableProjection.plane(view.size, p.y)
                ..translateByDouble(
                  p.x * TableProjection.unit,
                  p.z * TableProjection.unit,
                  0,
                  1,
                )
                ..rotateZ(-pose.angle);
              final half =
                  Offset(pose.width, pose.height) *
                  (TableProjection.unit * Field3DLayout.handUnit / 2);
              for (final x in [-half.dx, half.dx]) {
                for (final y in [-half.dy, half.dy]) {
                  final corner =
                      view.center +
                      MatrixUtils.transformPoint(transform, Offset(x, y));
                  expect(
                    view.contains(corner),
                    isTrue,
                    reason: '$self $i/$n $corner',
                  );
                }
              }
            }
          }
        }
      }
    });
  }
}
