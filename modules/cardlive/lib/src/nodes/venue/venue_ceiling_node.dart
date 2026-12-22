import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import 'light_beam_node.dart';
import 'venue_primitives.dart';

/// 吸音吊顶与双环悬浮灯架，含吊杆、灯具和动态光束。
final class VenueCeilingNode extends s.Node {
  VenueCeilingNode(VenuePalette palette)
    : super(name: 'Acoustic ceiling and suspended halo rig') {
    final navy = flatMaterial(.011, .020, .034);
    final panel = flatMaterial(.024, .034, .049);
    final frame = flatMaterial(.075, .091, .108);
    add(boxNode(v.Vector3(44, .25, 40), navy, v.Vector3(0, 11.1, -4)));
    // 长条吸音板分出顶棚纵深，吊环上方留有吊挂和检修结构。
    for (var i = 0; i < 15; i++) {
      final x = (i - 7) * 2.8;
      add(boxNode(v.Vector3(2.55, .16, 37), panel, v.Vector3(x, 10.78, -4)));
      if (i % 2 == 0) {
        add(
          boxNode(
            v.Vector3(.035, .025, 34),
            palette.gold,
            v.Vector3(x, 10.67, -4),
          ),
        );
      }
    }
    for (final z in [-17.0, -7.0, 3.0, 12.0]) {
      add(boxNode(v.Vector3(43, .22, .20), frame, v.Vector3(0, 10.4, z)));
    }
    for (var ring = 0; ring < 2; ring++) {
      final radius = ring == 0 ? 10.3 : 7.5;
      final y = ring == 0 ? 8.15 : 8.7;
      final center = v.Vector3(0, y, -5.4);
      add(ringNode(radius, .14, frame, center, depthScale: .72));
      add(
        ringNode(
          radius,
          .047,
          ring == 0 ? palette.warm : palette.ice,
          center - v.Vector3(0, .13, 0),
          depthScale: .72,
        ),
      );
      add(ringNode(radius + .22, .027, palette.gold, center, depthScale: .72));
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final x = math.cos(angle) * radius;
        final z = -5.4 + math.sin(angle) * radius * .72;
        add(
          rodNode(v.Vector3(x, y + .12, z), v.Vector3(x, 10.4, z), .035, frame),
        );
        if (ring == 0) {
          // 吊环外侧的吸音翼板和短桁架，不再只有悬空横杆。
          final raft = boxNode(
            v.Vector3(2.6, .20, 1.25),
            panel,
            v.Vector3(x * 1.13, y + .5, -5.4 + (z + 5.4) * 1.13),
          );
          raft.localTransform.rotateY(-angle);
          add(raft);
        }
        final source = v.Vector3(x, y - .24, z);
        add(cylinderNode(.23, .38, palette.ink, source));
        add(
          cylinderNode(
            .17,
            .025,
            ring == 0 ? palette.warm : palette.ice,
            source - v.Vector3(0, .20, 0),
          ),
        );
        if (i.isEven) {
          _addBeam(source - v.Vector3(0, .22, 0), i + ring * 2.3, ring.isEven);
        }
      }
    }
  }

  final _beams = <LightBeamNode>[];

  void _addBeam(v.Vector3 source, double phase, bool warm) {
    final beam = LightBeamNode(source: source, phase: phase, warm: warm);
    add(beam);
    _beams.add(beam);
  }

  void tick(double time) {
    for (final beam in _beams) {
      beam.tick(time);
    }
  }
}
