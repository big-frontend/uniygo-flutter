import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import 'venue_primitives.dart';

/// 阶梯观众席；座垫、椅背、扶手与过道灯按实例化批次构建。
final class VenueAudienceNode extends s.Node {
  VenueAudienceNode(VenuePalette palette) : super(name: 'Audience') {
    final structure = flatMaterial(.008, .014, .024);
    final upholstery = litMaterial(.055, .012, .023, roughness: .86);
    final backs = litMaterial(.026, .010, .020, roughness: .72);
    final armrests = flatMaterial(.035, .042, .052);
    final cushions = <v.Vector3>[];
    final backrests = <v.Vector3>[];
    final arms = <v.Vector3>[];
    final aisleLights = <v.Vector3>[];
    for (final side in [-1.0, 1.0]) {
      for (var row = 0; row < 4; row++) {
        final x = side * (14.0 + row * 1.65);
        final floorY = -.58 + row * .37;
        add(
          boxNode(
            v.Vector3(1.65, .42 + row * .37, 27.5),
            structure,
            v.Vector3(x, -.79 + row * .185, -3.5),
          ),
        );
        add(
          boxNode(
            v.Vector3(.025, .025, 27),
            palette.gold,
            v.Vector3(x - side * .72, floorY + .025, -3.5),
          ),
        );
        for (var seat = 0; seat < 20; seat++) {
          final z = -16.0 + seat * 1.3;
          // 两条横向过道有完整的脚下引导灯。
          if (seat == 6 || seat == 13) {
            aisleLights.add(v.Vector3(x, floorY + .035, z));
            continue;
          }
          cushions.add(v.Vector3(x, floorY + .40, z));
          backrests.add(v.Vector3(x + side * .27, floorY + .76, z));
          for (final dz in [-.39, .39]) {
            arms.add(v.Vector3(x, floorY + .60, z + dz));
          }
        }
      }
    }
    _addInstances(
      'Velvet seat cushions',
      v.Vector3(.64, .16, .7),
      upholstery,
      cushions,
    );
    _addInstances(
      'Upholstered seat backs',
      v.Vector3(.15, .7, .72),
      backs,
      backrests,
    );
    _addInstances('Seat armrests', v.Vector3(.66, .09, .075), armrests, arms);
    _addInstances(
      'Aisle markers',
      v.Vector3(1.25, .018, .045),
      palette.warm,
      aisleLights,
    );
  }

  void _addInstances(
    String name,
    v.Vector3 size,
    s.Material material,
    List<v.Vector3> points,
  ) {
    final mesh = s.InstancedMesh(
      geometry: s.CuboidGeometry(size),
      material: material,
    );
    for (final at in points) {
      mesh.addInstance(v.Matrix4.translation(at));
    }
    add(s.Node(name: name)..addComponent(s.InstancedMeshComponent(mesh)));
  }
}
