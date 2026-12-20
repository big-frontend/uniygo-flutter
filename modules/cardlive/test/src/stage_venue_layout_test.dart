import 'package:cardlive/src/stage/stage_venue_layout.dart';
import 'package:cardlive/src/stage/stage_camera_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('站位覆盖台面宽度和纵深，容量由可用区域决定', () {
    final positions = List.generate(
      StageVenueLayout.capacity,
      StageVenueLayout.slotPosition,
    );
    final xs = positions.map((p) => p.x).toSet().toList()..sort();
    final zs = positions.map((p) => p.z).toSet().toList()..sort();
    expect(xs.last - xs.first, greaterThan(StageVenueLayout.stageWidth * .75));
    expect(
      zs.last - zs.first,
      greaterThan(
        (StageVenueLayout.stageFrontZ - StageVenueLayout.backWallZ) * .75,
      ),
    );
    expect(StageVenueLayout.capacity, xs.length * zs.length);
    for (var i = 0; i < positions.length; i++) {
      for (var j = i + 1; j < positions.length; j++) {
        expect(
          positions[i].distanceTo(positions[j]),
          greaterThanOrEqualTo(3.0),
        );
      }
    }
  });
  test('默认机位以舞台为主体，距离接近参考构图而不是完整会场远景', () {
    final distance = stageFrameDistance(
      StageVenueLayout.overviewBounds,
      yaw: StageVenueLayout.initialYaw,
      pitch: StageVenueLayout.initialPitch,
      aspect: 2270 / 1215,
      target: StageVenueLayout.wideTarget,
      margin: 1.04,
    );
    expect(distance, inInclusiveRange(23, 27));
    expect(StageVenueLayout.initialPitch, lessThan(.22));
  });
  test('固定站位均在台上，评委席位于台口之外并保留通道', () {
    expect(
      StageVenueLayout.judgeZ - 1.4,
      greaterThan(StageVenueLayout.stageFrontZ),
    );
    final slots = <String>{};
    for (var i = 0; i < StageVenueLayout.capacity; i++) {
      final at = StageVenueLayout.slotPosition(i);
      expect(at.z, lessThanOrEqualTo(StageVenueLayout.monsterFrontZ));
      expect(at.z + 1.5, lessThan(StageVenueLayout.stageFrontZ));
      expect(at.z - 1.5, greaterThan(StageVenueLayout.backWallZ));
      expect(at.x.abs() + 1.5, lessThan(StageVenueLayout.stageWidth / 2));
      slots.add('${at.x},${at.z}');
    }
    expect(slots, hasLength(StageVenueLayout.capacity));
    expect(
      () => StageVenueLayout.slotPosition(StageVenueLayout.capacity),
      throwsRangeError,
    );
  });
}
