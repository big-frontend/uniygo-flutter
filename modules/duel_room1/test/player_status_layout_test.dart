import 'dart:ui';
import 'package:duel_room1/field/components/player_status/player_status_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerStatusLayout', () {
    test('名牌与额外卡组外沿对齐，分列下方和上方', () {
      const safe = Rect.fromLTRB(44, 0, 823, 374);
      for (final self in [true, false]) {
        final edge = self ? const Offset(321, 289) : const Offset(546, 85);
        final rect = PlayerStatusLayout.screenRect(
          isSelf: self,
          safeRect: safe,
          extraEdge: edge,
        );
        expect(self ? rect.right : rect.left, closeTo(edge.dx, .001));
        expect(self ? rect.top - edge.dy : edge.dy - rect.bottom, 8);
        final offscreen = PlayerStatusLayout.screenRect(
          isSelf: self,
          safeRect: safe,
          extraEdge: edge * 10,
        );
        expect(safe.contains(offscreen.topLeft), isTrue);
        expect(safe.contains(offscreen.bottomRight), isTrue);
      }
    });

    test('卡内文字/头像坐标完整落在卡片高度内', () {
      expect(
        PlayerStatusLayout.avatarCenterY - PlayerStatusLayout.avatarRadius,
        greaterThanOrEqualTo(0.0),
      );
      expect(
        PlayerStatusLayout.lpCenterY,
        lessThan(PlayerStatusLayout.cardHeight - PlayerStatusLayout.padding),
      );
    });
  });
}
