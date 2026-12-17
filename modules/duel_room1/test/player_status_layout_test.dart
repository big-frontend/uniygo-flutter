import 'package:duel_room1/field/util/duel_field_layout.dart';
import 'package:duel_room1/field/components/player_status/player_status_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerStatusLayout', () {
    test('我方卡贴靠左下额外卡组外侧，对方卡贴靠右上额外卡组外侧', () {
      final boardLeft = DuelFieldLayout.colX[0] - DuelFieldLayout.slotWidth / 2;
      final boardRight = DuelFieldLayout.colX[6] + DuelFieldLayout.slotWidth / 2;
      final selfRight =
          PlayerStatusLayout.selfCenterX + PlayerStatusLayout.cardWidth / 2;
      final oppLeft =
          PlayerStatusLayout.oppCenterX - PlayerStatusLayout.cardWidth / 2;
      expect(boardLeft - selfRight, closeTo(PlayerStatusLayout.boardGap, 1e-9));
      expect(oppLeft - boardRight, closeTo(PlayerStatusLayout.boardGap, 1e-9));
      expect(
        PlayerStatusLayout.selfCenterY,
        closeTo(DuelFieldLayout.extraSlotPos(isSelf: true).dy, 1e-9),
      );
      expect(
        PlayerStatusLayout.oppCenterY,
        closeTo(DuelFieldLayout.extraSlotPos(isSelf: false).dy, 1e-9),
      );
      expect(
        PlayerStatusLayout.leftEdge,
        closeTo(
          PlayerStatusLayout.selfCenterX - PlayerStatusLayout.cardWidth / 2,
          1e-9,
        ),
      );
      expect(
        PlayerStatusLayout.rightEdge,
        closeTo(
          PlayerStatusLayout.oppCenterX + PlayerStatusLayout.cardWidth / 2,
          1e-9,
        ),
      );
    });

    test('双卡分居对角且都在相机内容高度（510）内', () {
      final half = PlayerStatusLayout.cardHeight / 2;
      // 对方右上（y<0），我方左下（y>0）。
      expect(PlayerStatusLayout.oppCenterY, lessThan(0));
      expect(PlayerStatusLayout.selfCenterY, greaterThan(0));
      expect(PlayerStatusLayout.selfCenterY + half, lessThanOrEqualTo(255));
      expect(-(PlayerStatusLayout.oppCenterY - half), lessThanOrEqualTo(255));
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
