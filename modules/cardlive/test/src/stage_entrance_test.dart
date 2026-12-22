import 'dart:math' as math;
import 'package:cardlive/src/stage/summon/magician_flight.dart';
import 'package:cardlive/src/stage/summon/clay_rise.dart';
import 'package:cardlive/src/stage/summon/spark_entrance.dart';
import 'package:cardlive/src/stage/stage_venue_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as v;

void main() {
  test('黑魔导女孩先从高处降下，飞完一圈后悬停挥杖，再落至任意分配位', () {
    for (var i = 0; i < StageVenueLayout.capacity; i++) {
      final slot = StageVenueLayout.slotPosition(i);
      v.Vector3 feet(double t) => MagicianFlight.at(t, slot).feet;
      expect(feet(-MagicianFlight.drop).y, greaterThan(feet(0).y + 4));
      expect(feet(MagicianFlight.lapEnd).distanceTo(feet(0)), lessThan(1e-6));
      var angle = 0.0;
      var prev = feet(0);
      for (var frame = 1; frame <= 240; frame++) {
        final p = feet(frame * MagicianFlight.lapEnd / 240);
        expect(p.y, greaterThan(2.5));
        expect(p.x.abs(), lessThan(StageVenueLayout.stageWidth / 2));
        final delta =
            math.atan2(p.x, p.z + 6.45) - math.atan2(prev.x, prev.z + 6.45);
        angle += math.atan2(math.sin(delta), math.cos(delta));
        prev = p;
      }
      expect(angle, closeTo(2 * math.pi, 1e-5));
      expect(feet(MagicianFlight.release).y, greaterThan(1));
      expect(
        feet(MagicianFlight.hover).distanceTo(feet(MagicianFlight.descent)),
        lessThan(1e-6),
      );
      expect(feet(MagicianFlight.touchdown).distanceTo(slot), lessThan(1e-6));
    }
  });
  test('黏土侠分层定型，脚部先于胸口和脸部', () {
    final mid = ClayRise.heightAt(2.3);
    expect(ClayRise.heightAt(.3), 0);
    expect(ClayRise.formed(.16, mid), 1);
    expect(ClayRise.formed(.91, mid), 0);
    expect(ClayRise.formed(1, ClayRise.heightAt(4.2) * 1.07), 1);
  });
  test('电光人走完右侧过道再经过排间通道，站稳后朝向观众', () {
    for (var i = 0; i < StageVenueLayout.capacity; i++) {
      final slot = StageVenueLayout.slotPosition(i);
      final route = SparkRoute(slot);
      expect(route.at(0).x, lessThan(-StageVenueLayout.stageWidth / 2));
      expect(route.at(route.walkingTime).distanceTo(slot), lessThan(1e-6));
      expect(route.heading(route.walkingTime), closeTo(0, 1e-6));
      expect(route.at(route.walkingTime + 2).distanceTo(slot), lessThan(1e-6));
    }
  });
}
