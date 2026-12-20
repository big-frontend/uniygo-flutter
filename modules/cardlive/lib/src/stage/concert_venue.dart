import 'dart:math' as math;
import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;
import 'stage_venue_layout.dart';

/// 深色演播厅：香槟金吊环、吸音吊顶、实体侧屏与有过道的阶梯座席。
class ConcertVenue {
  final root = s.Node(name: 'Concert venue');
  final _audienceWall = s.Node(name: 'Rear of auditorium');
  static const _audienceZ = 15.45;

  // 环场反拍需要裁判席背墙。全景机位退到场外时让出视线。
  void updateSightline(v.Vector3 eye) {
    _audienceWall.visible = eye.z < _audienceZ - .55;
  }

  final _beams = <({s.Node node, v.Vector3 source, double phase})>[];
  final _pixels = <s.UnlitMaterial>[];
  final _ink = s.UnlitMaterial()
    ..baseColorFactor = v.Vector4(.004, .007, .014, 1);
  final _gold = s.UnlitMaterial()
    ..baseColorFactor = v.Vector4(.65, .38, .12, 1);
  final _warm = s.UnlitMaterial()
    ..baseColorFactor = v.Vector4(.95, .76, .43, 1);
  final _ice = s.UnlitMaterial()..baseColorFactor = v.Vector4(.12, .50, .67, 1);

  ConcertVenue() {
    _buildArchitecture();
    _buildDeck();
    _buildBackdrop();
    _buildCeiling();
    _buildAudience();
    _buildLighting();
    tick(0, 0);
  }

  void _buildArchitecture() {
    root.add(_box(v.Vector3(80, .2, 80), _ink, v.Vector3(0, -1.06, 0)));
    final wall = _flat(.009, .015, .025);
    final panel = _flat(.017, .026, .039);
    root.add(_box(v.Vector3(45, 12, .45), wall, v.Vector3(0, 4.9, -23)));
    _audienceWall.localTransform = v.Matrix4.translationValues(
      0,
      0,
      _audienceZ,
    );
    _audienceWall.add(_box(v.Vector3(45, 12, .4), wall, v.Vector3(0, 4.9, 0)));
    for (var i = -5; i <= 5; i++) {
      final x = i * 4.0;
      _audienceWall.add(
        _box(v.Vector3(3.8, 8, .2), panel, v.Vector3(x, 4, -.28)),
      );
      _audienceWall.add(
        _box(v.Vector3(2.1, .05, .04), _ice, v.Vector3(x, 1, -.4)),
      );
      _audienceWall.add(
        _box(v.Vector3(.04, 5.6, .04), _gold, v.Vector3(x + 1.8, 4.5, -.4)),
      );
    }
    _audienceWall.add(
      _box(v.Vector3(44, .12, .15), _gold, v.Vector3(0, 8.8, -.24)),
    );
    root.add(_audienceWall);
    // 侧墙有间隔的吸音板与洗墙灯，形成封闭场馆的纵深。
    for (final side in [-1.0, 1.0]) {
      root.add(
        _box(v.Vector3(.4, 11, 39), wall, v.Vector3(side * 22, 4.4, -4)),
      );
      for (var bay = 0; bay < 9; bay++) {
        final z = -20.0 + bay * 4.2;
        final rib = _box(
          v.Vector3(.30, 7.8, 2.9),
          panel,
          v.Vector3(side * 21.6, 3.4, z),
        );
        rib.localTransform.rotateY(side * .12);
        root.add(rib);
        root.add(
          _box(
            v.Vector3(.08, 6.3, .045),
            _gold,
            v.Vector3(side * 21.35, 3.4, z - 1.35),
          ),
        );
        root.add(
          _box(v.Vector3(.1, .035, 2.2), _ice, v.Vector3(side * 21.3, .25, z)),
        );
      }
      root.add(
        _box(v.Vector3(.16, .15, 38), _gold, v.Vector3(side * 21.1, 8.8, -4)),
      );
    }
  }

  void _buildDeck() {
    const width = StageVenueLayout.stageWidth;
    const front = StageVenueLayout.stageFrontZ;
    const rear = StageVenueLayout.backWallZ;
    const depth = front - rear;
    final center = (front + rear) / 2;
    root.add(
      _box(v.Vector3(width, .36, depth), _ink, v.Vector3(0, -.23, center)),
    );
    // 哑光石墨地砖：低对比接缝保留比例，不用亮灰平面抢模型的光。
    final tiles = [_flat(.022, .032, .045), _flat(.018, .027, .039)];
    for (var x = 0; x < 6; x++) {
      for (var z = 0; z < 6; z++) {
        root.add(
          _box(
            v.Vector3(width / 6 - .025, .04, depth / 6 - .025),
            tiles[(x + z) % 2],
            v.Vector3(
              -width / 2 + (x + .5) * width / 6,
              -.045,
              rear + (z + .5) * depth / 6,
            ),
          ),
        );
      }
    }
    for (final y in [-.12, -.34]) {
      root.add(
        _box(
          v.Vector3(width + .05, .025, .035),
          _warm,
          v.Vector3(0, y, front + .025),
        ),
      );
      for (final side in [-1.0, 1.0]) {
        root.add(
          _box(
            v.Vector3(.035, .025, depth),
            _gold,
            v.Vector3(side * (width / 2 + .025), y, center),
          ),
        );
      }
    }
    // 台面细金属嵌边，台口留出表演者活动范围。
    root.add(
      _box(
        v.Vector3(width - .7, .012, .025),
        _gold,
        v.Vector3(0, -.017, front - .35),
      ),
    );
    for (final side in [-1.0, 1.0]) {
      root.add(
        _box(
          v.Vector3(.025, .012, depth - .7),
          _gold,
          v.Vector3(side * (width / 2 - .35), -.017, center),
        ),
      );
      for (var step = 0; step < 3; step++) {
        final at = v.Vector3(
          side * 9.0,
          -.43 - step * .16,
          front + .35 + step * .65,
        );
        root.add(_box(v.Vector3(2.2, .16, .65), _flat(.018, .027, .036), at));
        root.add(
          _box(v.Vector3(2.15, .02, .025), _warm, at + v.Vector3(0, .085, .28)),
        );
      }
    }
    final carpet = _flat(.018, .015, .022);
    root.add(
      _box(
        v.Vector3(15.5, .05, 3.7),
        carpet,
        v.Vector3(0, -.94, StageVenueLayout.judgeZ),
      ),
    );
    for (final z in [
      StageVenueLayout.judgeZ - 1.8,
      StageVenueLayout.judgeZ + 1.8,
    ]) {
      root.add(
        _box(v.Vector3(15.4, .014, .025), _gold, v.Vector3(0, -.906, z)),
      );
    }
    for (var i = 0; i < 11; i++) {
      root.add(
        _box(
          v.Vector3(.22, .018, .07),
          _warm,
          v.Vector3((i - 5) * 1.65, -.89, StageVenueLayout.judgeZ + 2.5),
        ),
      );
    }
  }

  void _buildBackdrop() {
    final wall = s.Node(
      name: 'Proscenium and LED wall',
      localTransform: v.Matrix4.translationValues(
        0,
        0,
        StageVenueLayout.backWallZ,
      ),
    );
    final graphite = _flat(.012, .019, .032);
    wall.add(_box(v.Vector3(20.5, 7.4, .7), _ink, v.Vector3(0, 3.5, -.25)));
    // 三重门框像演播厅的实体舞美，窄灯带留出暗部层次。
    for (var layer = 0; layer < 3; layer++) {
      final halfWidth = 9.0 + layer * .48;
      final top = 6.65 + layer * .32;
      final z = .12 - layer * .18;
      final trim = layer == 1 ? _warm : _gold;
      wall.add(
        _box(v.Vector3(halfWidth * 2, .055, .09), trim, v.Vector3(0, top, z)),
      );
      for (final side in [-1.0, 1.0]) {
        wall.add(
          _box(
            v.Vector3(.055, top - .25, .09),
            trim,
            v.Vector3(side * halfWidth, (top + .25) / 2, z),
          ),
        );
      }
    }
    wall.add(_box(v.Vector3(17.5, 5.6, .18), graphite, v.Vector3(0, 3.35, .2)));
    for (var i = 0; i < 43; i++) {
      final pixel = _flat(.015, .06, .09);
      _pixels.add(pixel);
      wall.add(
        _box(
          v.Vector3(.376, 5.28, .04),
          pixel,
          v.Vector3((i - 21) * .4, 3.35, .32),
        ),
      );
    }
    // 屏幕的分层地平线和中央钻石标记，呼应卡牌世界的几何语言。
    for (final y in [.85, 5.85]) {
      wall.add(_box(v.Vector3(16.6, .018, .025), _ice, v.Vector3(0, y, .37)));
    }
    final emblem = s.Node(
      localTransform: v.Matrix4.translationValues(0, 3.45, .41),
    );
    for (final radius in [.66, 1.0]) {
      final vertices = [
        v.Vector3(0, radius, 0),
        v.Vector3(radius * .72, 0, 0),
        v.Vector3(0, -radius, 0),
        v.Vector3(-radius * .72, 0, 0),
      ];
      for (var i = 0; i < 4; i++) {
        emblem.add(_rod(vertices[i], vertices[(i + 1) % 4], .024, _warm));
      }
    }
    wall.add(emblem);
    for (final side in [-1.0, 1.0]) {
      final wing = s.Node(
        localTransform: v.Matrix4.translationValues(side * 10.6, 0, 1.0)
          ..rotateY(-side * .24),
      );
      wing.add(_box(v.Vector3(1.55, 6.5, .32), graphite, v.Vector3(0, 3.3, 0)));
      for (var strip = 0; strip < 5; strip++) {
        wing.add(
          _box(
            v.Vector3(.06, 5.8, .04),
            strip.isEven ? _ice : _gold,
            v.Vector3((strip - 2) * .25, 3.3, .2),
          ),
        );
      }
      wall.add(wing);
    }
    root.add(wall);
  }

  void _buildCeiling() {
    final roof = s.Node(name: 'Acoustic ceiling and suspended halo rig');
    final navy = _flat(.011, .020, .034);
    final panel = _flat(.024, .034, .049);
    final frame = _flat(.075, .091, .108);
    roof.add(_box(v.Vector3(44, .25, 40), navy, v.Vector3(0, 11.1, -4)));
    // 长条吸音板分出顶棚纵深，吊环上方留有吊挂和检修结构。
    for (var i = 0; i < 15; i++) {
      final x = (i - 7) * 2.8;
      roof.add(_box(v.Vector3(2.55, .16, 37), panel, v.Vector3(x, 10.78, -4)));
      if (i % 2 == 0) {
        roof.add(
          _box(v.Vector3(.035, .025, 34), _gold, v.Vector3(x, 10.67, -4)),
        );
      }
    }
    for (final z in [-17.0, -7.0, 3.0, 12.0]) {
      roof.add(_box(v.Vector3(43, .22, .20), frame, v.Vector3(0, 10.4, z)));
    }
    for (var ring = 0; ring < 2; ring++) {
      final radius = ring == 0 ? 10.3 : 7.5;
      final y = ring == 0 ? 8.15 : 8.7;
      final center = v.Vector3(0, y, -5.4);
      roof.add(_ring(radius, .14, frame, center, depthScale: .72));
      roof.add(
        _ring(
          radius,
          .047,
          ring == 0 ? _warm : _ice,
          center - v.Vector3(0, .13, 0),
          depthScale: .72,
        ),
      );
      roof.add(_ring(radius + .22, .027, _gold, center, depthScale: .72));
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final x = math.cos(angle) * radius;
        final z = -5.4 + math.sin(angle) * radius * .72;
        roof.add(
          _rod(v.Vector3(x, y + .12, z), v.Vector3(x, 10.4, z), .035, frame),
        );
        if (ring == 0) {
          // 吊环外侧的吸音翼板和短桁架，不再只有悬空横杆。
          final raft = _box(
            v.Vector3(2.6, .20, 1.25),
            panel,
            v.Vector3(x * 1.13, y + .5, -5.4 + (z + 5.4) * 1.13),
          );
          raft.localTransform.rotateY(-angle);
          roof.add(raft);
        }
        final source = v.Vector3(x, y - .24, z);
        roof.add(_cylinder(.23, .38, _ink, source));
        roof.add(
          _cylinder(
            .17,
            .025,
            ring == 0 ? _warm : _ice,
            source - v.Vector3(0, .20, 0),
          ),
        );
        if (i.isEven) {
          _addBeam(source - v.Vector3(0, .22, 0), i + ring * 2.3, ring.isEven);
        }
      }
    }
    root.add(roof);
  }

  void _buildAudience() {
    final structure = _flat(.008, .014, .024);
    final upholstery = _lit(.055, .012, .023, roughness: .86);
    final backs = _lit(.026, .010, .020, roughness: .72);
    final armrests = _flat(.035, .042, .052);
    final cushions = <v.Vector3>[];
    final backrests = <v.Vector3>[];
    final arms = <v.Vector3>[];
    final aisleLights = <v.Vector3>[];
    for (final side in [-1.0, 1.0]) {
      for (var row = 0; row < 4; row++) {
        final x = side * (14.0 + row * 1.65);
        final floorY = -.58 + row * .37;
        root.add(
          _box(
            v.Vector3(1.65, .42 + row * .37, 27.5),
            structure,
            v.Vector3(x, -.79 + row * .185, -3.5),
          ),
        );
        root.add(
          _box(
            v.Vector3(.025, .025, 27),
            _gold,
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
    _boxInstances(
      'Velvet seat cushions',
      v.Vector3(.64, .16, .7),
      upholstery,
      cushions,
    );
    _boxInstances(
      'Upholstered seat backs',
      v.Vector3(.15, .7, .72),
      backs,
      backrests,
    );
    _boxInstances('Seat armrests', v.Vector3(.66, .09, .075), armrests, arms);
    _boxInstances(
      'Aisle markers',
      v.Vector3(1.25, .018, .045),
      _warm,
      aisleLights,
    );
  }

  void _buildLighting() {
    // 保持少量真正的投光灯；装饰灯用自发光材质而不增加灯光求解次数。
    for (final x in [-5.0, 5.0]) {
      root.add(
        s.Node(localTransform: v.Matrix4.translationValues(x, 6.7, 3))
          ..addComponent(
            s.SpotLightComponent(
              s.SpotLight(
                color: x < 0 ? v.Vector3(1, .86, .68) : v.Vector3(.65, .83, 1),
                intensity: 38,
                range: 34,
                direction: v.Vector3(-x, -6.7, -7),
                innerConeAngle: .45,
                outerConeAngle: 1.05,
                castsShadow: x < 0,
                shadowSoftness: 2,
                shadowNormalBias: .03,
              ),
            ),
          ),
      );
    }
  }

  void _addBeam(v.Vector3 source, double phase, bool warm) {
    final material = _flat(warm ? .85 : .18, warm ? .61 : .51, warm ? .28 : .85)
      ..alphaMode = s.AlphaMode.blend
      ..baseColorFactor.w = .014;
    final node = s.Node(
      mesh: s.Mesh(
        s.CylinderGeometry(
          bottomRadius: .8,
          topRadius: .05,
          height: 1,
          radialSegments: 16,
          topCap: false,
          bottomCap: false,
        ),
        material,
      ),
    )..castsShadows = false;
    root.add(node);
    _beams.add((node: node, source: source, phase: phase));
  }

  void _boxInstances(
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
    root.add(s.Node(name: name)..addComponent(s.InstancedMeshComponent(mesh)));
  }

  s.UnlitMaterial _flat(double r, double g, double b) =>
      s.UnlitMaterial()..baseColorFactor = v.Vector4(r, g, b, 1);

  s.PhysicallyBasedMaterial _lit(
    double r,
    double g,
    double b, {
    double metallic = 0,
    double roughness = .55,
  }) => s.PhysicallyBasedMaterial()
    ..baseColorFactor = v.Vector4(r, g, b, 1)
    ..metallicFactor = metallic
    ..roughnessFactor = roughness;

  s.Node _box(v.Vector3 size, s.Material material, v.Vector3 at) => s.Node(
    mesh: s.Mesh(s.CuboidGeometry(size), material),
    localTransform: v.Matrix4.translation(at),
  );

  s.Node _cylinder(
    double radius,
    double height,
    s.Material material,
    v.Vector3 at,
  ) => s.Node(
    mesh: s.Mesh(
      s.CylinderGeometry(
        bottomRadius: radius,
        topRadius: radius,
        height: height,
        radialSegments: 16,
      ),
      material,
    ),
    localTransform: v.Matrix4.translation(at),
  );

  s.Node _ring(
    double radius,
    double thickness,
    s.Material material,
    v.Vector3 at, {
    double depthScale = 1,
  }) => s.Node(
    mesh: s.Mesh(
      s.TorusGeometry(
        radius: radius,
        tubeRadius: thickness,
        radialSegments: 96,
        tubularSegments: 6,
      ),
      material,
    ),
    localTransform: v.Matrix4.translation(at)
      ..scaleByDouble(1, 1, depthScale, 1),
  );

  s.Node _rod(
    v.Vector3 start,
    v.Vector3 end,
    double width,
    s.Material material,
  ) {
    final direction = end - start;
    return s.Node(
      mesh: s.Mesh(
        s.CuboidGeometry(v.Vector3(width, direction.length, width)),
        material,
      ),
      localTransform: v.Matrix4.compose(
        (start + end) * .5,
        v.Quaternion.fromTwoVectors(v.Vector3(0, 1, 0), direction.normalized()),
        v.Vector3.all(1),
      ),
    );
  }

  void tick(double time, double dt) {
    for (var i = 0; i < _pixels.length; i++) {
      final wave = .5 + .5 * math.sin(time * .35 + i * .18);
      final crest = math
          .pow(.5 + .5 * math.sin(time * .22 - i * .11), 5)
          .toDouble();
      _pixels[i].baseColorFactor = v.Vector4(
        .012 + crest * .16,
        .035 + wave * .08 + crest * .04,
        .08 + wave * .14,
        1,
      );
    }
    for (final beam in _beams) {
      final target = v.Vector3(
        math.sin(time * .19 + beam.phase) * 8,
        0,
        -6 + math.cos(time * .17 + beam.phase) * 7,
      );
      final direction = beam.source - target;
      beam.node.localTransform = v.Matrix4.compose(
        (beam.source + target) * .5,
        v.Quaternion.fromTwoVectors(v.Vector3(0, 1, 0), direction.normalized()),
        v.Vector3(1, direction.length, 1),
      );
    }
  }
}
