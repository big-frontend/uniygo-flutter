import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

import '../stage/stage_controller.dart';
import '../stage/stage_venue_layout.dart';
import '../stage/summon/clay_rise.dart';
import '../stage/summon/dragon_breach.dart';
import '../stage/summon/magician_flight.dart';
import '../stage/summon/spark_entrance.dart';
import '../stage/summon/stage_entrance.dart';
import '../util/model_bounds.dart';
import 'effects/summon_arrival_node.dart';

/// 舞台上的单个怪兽演员节点：模型、朝向、脚下光环与动作片段管理。
final class StageActorNode extends scene.Node {
  factory StageActorNode.fromTemplate(StageActor actor, scene.Node template) {
    final model = template.clone();
    final bounds = stageModelBounds(model);
    if (bounds == null) throw StateError('无法获取模型尺寸');
    final dimensions = bounds.max - bounds.min;
    final scale =
        2.5 /
        math.max(
          dimensions.y,
          math.max(dimensions.x / 1.2, dimensions.z / 1.2),
        );
    final center = bounds.center;
    final normalization = vm.Matrix4.identity()
      ..scaleByDouble(scale, scale, scale, 1)
      ..translateByDouble(-center.x, -bounds.min.y, -center.z, 1);
    return StageActorNode._(actor, model, normalization);
  }

  StageActorNode._(this.actor, this.model, vm.Matrix4 normalization)
    : super(name: 'Actor ${actor.id}') {
    // 动作、尺寸归一化、GLB 导入变换各占一层；动画不能覆盖尺寸和坐标轴。
    _turn = scene.Node(name: 'Monster ${actor.id}')
      ..add(
        scene.Node(name: 'Model fit', localTransform: normalization)
          ..add(model),
      );
    // Scene 导入 GLB 后正面朝 -Z，转向位于 +Z 的舞台镜头。
    _turn.localTransform = vm.Matrix4.rotationY(math.pi);
    for (final animation in model.parsedAnimations) {
      clips[animation.name] = model.createAnimationClip(animation)..weight = 0;
    }
    final idle = clips['Idle'];
    if (idle != null) {
      idle
        ..loop = true
        ..weight = 1
        ..play();
    }
    entrance = switch (actor.monster.code) {
      38033121 => MagicianEntrance(model.getChildByName('WandTip')!),
      89631139 => DragonBreach(model, slifer: false),
      10000020 => DragonBreach(model, slifer: true),
      84327329 => ClayRise(model),
      20721928 => SparkEntrance(
        model.getChildByName('GunGrip')!,
        StageVenueLayout.slotPosition(actor.slot),
      ),
      _ => null,
    };
    if (entrance == null) {
      play('Summon');
    } else {
      idle?.weight = 0;
    }

    _halo = scene.UnlitMaterial();
    add(_turn);
    add(
      scene.Node(
        mesh: scene.Mesh(
          scene.CylinderGeometry(
            bottomRadius: 1.22,
            topRadius: 1.22,
            height: 0.025,
            radialSegments: 64,
          ),
          _halo,
        ),
        localTransform: vm.Matrix4.translationValues(0, -0.035, 0),
      ),
    );
    add(
      scene.Node(
        mesh: scene.Mesh(
          scene.CylinderGeometry(
            bottomRadius: 1.17,
            topRadius: 1.17,
            height: 0.08,
            radialSegments: 64,
          ),
          scene.UnlitMaterial()
            ..baseColorFactor = vm.Vector4(0.028, 0.032, 0.025, 1),
        ),
        localTransform: vm.Matrix4.translationValues(0, 0.005, 0),
      ),
    );
    localTransform = vm.Matrix4.diagonal3Values(0.001, 0.001, 0.001);
  }

  // 同一实例同时只播一个单次动作，其他怪兽的时钟互不影响。
  final clips = <String, scene.AnimationClip>{};
  scene.AnimationClip? _action;

  bool get busy => entrance != null || _action != null;

  bool play(String name) {
    final next = clips[name];
    if (next == null || busy) return false;
    _action = next;
    next.replay();
    return true;
  }

  void tickMotion() {
    final sequence = entrance;
    if (sequence != null) {
      final sample = sequence.motion(age);
      if (sample != null) {
        final clip = clips[sample.name]!;
        if (_action != clip) _action?.weight = 0;
        _action = clip;
        clip
          ..weight = 1
          ..seek(sample.time);
      }
      return;
    }
    final action = _action;
    if (action == null) return;
    // 已停止的片段仍参与引擎权重归一化，结束时须清零。
    final mix = action.playing
        ? (action.playbackTime / .16).clamp(0.0, 1.0)
        : 0.0;
    action.weight = mix;
    final idle = clips['Idle'];
    if (idle != null) {
      idle.weight = 1 - mix;
      if (!action.playing) idle.replay();
    }
    if (!action.playing) _action = null;
  }

  final StageActor actor;
  final scene.Node model;
  late final scene.Node _turn;
  late final scene.UnlitMaterial _halo;
  SummonArrivalNode? arrival;
  StageEntrance? entrance;
  StageShot? shot;
  double cameraEnd = 0;
  double age = 0;
  double? exitAge;
  vm.Vector3 stagePosition = vm.Vector3.zero();
  vm.Vector3 destination = vm.Vector3.zero();

  void setMotionPose(vm.Matrix4 pose) {
    _turn.localTransform = pose;
  }

  void setBaseVisible(bool visible) {
    for (final child in children) {
      if (!identical(child, _turn)) child.visible = visible;
    }
  }

  /// 更新脚下光环颜色：选中时高亮，未选中时压暗，透明度始终保持 1。
  void setHalo({required Color accent, required bool selected}) {
    final factor = selected ? 1.0 : .35;
    _halo.baseColorFactor = vm.Vector4(
      accent.r * factor,
      accent.g * factor,
      accent.b * factor,
      1,
    );
  }
}
