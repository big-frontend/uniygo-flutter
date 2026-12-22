import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import 'venue_architecture_node.dart';
import 'venue_audience_node.dart';
import 'venue_backdrop_node.dart';
import 'venue_ceiling_node.dart';
import 'venue_deck_node.dart';
import 'venue_lighting_node.dart';
import 'venue_primitives.dart';

/// 深色演播厅根节点：组合建筑、台面、背景、吊顶、观众席与灯光。
final class ConcertVenueNode extends s.Node {
  ConcertVenueNode() : super(name: 'Concert venue') {
    final palette = VenuePalette();
    _architecture = VenueArchitectureNode(palette);
    _backdrop = VenueBackdropNode(palette);
    _ceiling = VenueCeilingNode(palette);
    addAll([
      _architecture,
      VenueDeckNode(palette),
      _backdrop,
      _ceiling,
      VenueAudienceNode(palette),
      VenueLightingNode(),
    ]);
    tick(0, 0);
  }

  late final VenueArchitectureNode _architecture;
  late final VenueBackdropNode _backdrop;
  late final VenueCeilingNode _ceiling;

  /// 环场机位退到观众席后方时隐藏背墙，避免遮挡视线。
  void updateSightline(v.Vector3 eye) => _architecture.updateSightline(eye);

  void tick(double time, double dt) {
    _backdrop.tick(time);
    _ceiling.tick(time);
  }
}
