import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as s;
import 'package:vector_math/vector_math.dart' as v;

import '../../stage/stage_venue_layout.dart';
import 'judge_station_node.dart';

const concertJudgeNames = ['武藤游戏', '游城十代', '不动游星', '九十九游马'];
const concertJudgeAssets = [
  'yugi_muto',
  'jaden_yuki',
  'yusei_fudo',
  'yuma_tsukumo',
];

/// 台下四位评委的根节点，统一管理转身欢迎反应。
final class ConcertJudgesNode extends s.Node {
  ConcertJudgesNode._() : super(name: 'Offstage judges');

  final _stations = <JudgeStationNode>[];
  double _reaction = 0;

  static Future<ConcertJudgesNode> create() async {
    final judges = ConcertJudgesNode._();
    for (var i = 0; i < 4; i++) {
      final accent = [
        v.Vector3(.65, .32, 1),
        v.Vector3(1, .12, .08),
        v.Vector3(.05, .45, 1),
        v.Vector3(1, .24, .08),
      ][i];
      final at = v.Vector3((1.5 - i) * 3.1, -.92, StageVenueLayout.judgeZ);
      final station = await JudgeStationNode.create(
        index: i,
        name: concertJudgeNames[i],
        asset: concertJudgeAssets[i],
        at: at,
        accent: accent,
      );
      judges.add(station);
      judges._stations.add(station);
    }
    return judges;
  }

  void react() {
    _reaction = 1;
  }

  void tick(double dt) {
    _reaction = math.max(0, _reaction - dt * .6);
    for (final station in _stations) {
      station.applyReaction(_reaction);
    }
  }
}
