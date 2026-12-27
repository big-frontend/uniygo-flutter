import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../components/camera_rig.dart';
import '../components/zone/zone_grid_component.dart';
import '../util/direct_attack_anchor.dart';
import '../util/tween_3d.dart';
import 'particle_system_3d.dart';
import 'vfx_runtime.dart';

/// 攻击宣言、冲刺、命中及光束。攻守数值由卡面常驻角标展示。
class BattleVfxComponent extends Component3D {
  BattleVfxComponent({required this.zoneGrid, required this.cameraRig});

  final ZoneGridComponent zoneGrid;
  final CameraRig cameraRig;
  TweenEngine3D get tweens => VfxRuntime.instance.tweens;
  ParticleSystem3D get particles => VfxRuntime.instance.particles;

  void _spawnTransient(
    Component3D component, {
    required double ttl,
    void Function()? onDone,
  }) => VfxRuntime.instance.spawnTransient(component, ttl: ttl, onDone: onDone);

  void sync(DuelAttackState? prev, DuelAttackState next, DuelBoardState board) {
    // 攻击宣言：按 attackEventId（单调递增）diff——字符串 key diff
    // 会吞掉「同攻击方+同目标」的连续攻击（biz 900ms 清理窗口期内
    // 第二次 MSG_ATTACK 无 diff）。
    if (prev != null &&
        next.attackEventId != prev.attackEventId &&
        next.lastAttackFrom != null) {
      _playAttack(next, board);
    }
  }

  void _playAttack(DuelAttackState attack, DuelBoardState board) {
    final fromKey = attack.lastAttackFrom!;
    final toKey = attack.lastAttackTo;
    if (zoneGrid.at(fromKey) == null) return;
    // 冲刺起点要在 lunge 之前定格：lunge 会持续改卡的位置，
    // 命中回调里读到的已经是扑到一半的位置，算不出被打方的滑退方向。
    final attackerOrigin = zoneGrid.slotCardCenter(fromKey);
    final targetPos = toKey != null ? zoneGrid.slotCardCenter(toKey) : null;
    // 直接攻击时冲向**被打的那一侧**牌手锚点：对方怪兽打我方要朝 +Z 冲，
    // 不能沿用固定的 -Z（那会让它朝自己半场冲，看起来像打空）。
    final impactPos =
        targetPos ??
        directAttackImpactFor(
          myController: board.myController,
          attackerZoneKey: fromKey,
        );
    // 卡牌平铺后卡心离地只有 0.03：命中特效/光束要抬到卡面上方，
    // 否则半张闪光片和整根光束都会被地砖切掉一半。
    final impactVfxPos = impactPos + Vector3(0, 0.10, 0);
    zoneGrid.lunge(
      fromKey,
      impactPos,
      onImpact: () {
        // 被打方沿「攻击者 → 目标」方向滑退 220ms（设计稿第 07 行
        // 「冲刺 180 + 命中 220」）。目标为空 = 直接攻击，没有立牌可推。
        if (toKey != null && attackerOrigin != null) {
          zoneGrid.shove(toKey, impactPos - attackerOrigin);
        }
        playImpactVfx(impactVfxPos);
        cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    // 高攻怪追加光束
    final atkValue = board.fieldCards[fromKey]?.attack ?? 0;
    if (atkValue >= 2000) {
      final from = zoneGrid.slotCardCenter(fromKey);
      if (from != null) {
        playBeamVfx(from + Vector3(0, 0.10, 0), impactVfxPos);
      }
    }
  }

  // ───────────────────────── 攻击 ─────────────────────────

  /// 攻击光束（高攻怪追加）：从 [from] 到 [to] 的瞬时圆柱光束。
  void playBeamVfx(Vector3 from, Vector3 to, {ui.Color? color}) {
    final cyber = CyberSkin.isOn;
    final beamColor =
        color ?? (cyber ? CyberPalette.beam : CyberPalette.classicBeam);
    final dir = to - from;
    final length = dir.length;
    if (length < 1e-3) return;
    final material = UnlitMaterial(albedoColor: beamColor);
    final beam = MeshComponent(
      mesh: CylinderMesh(
        radius: 0.09,
        height: 1,
        segments: 12,
        material: material,
      ),
      position: (from + to) / 2,
    );
    // 圆柱轴 Y → dir：axis = Y × dir，angle = acos(Y·dir)
    final d = dir.normalized();
    final axis = Vector3(0, 1, 0).cross(d);
    final angle = math.acos(d.y.clamp(-1.0, 1.0));
    if (axis.length > 1e-4) {
      beam.rotation.setFrom(Quaternion.axisAngle(axis.normalized(), angle));
    } else if (d.y < 0) {
      beam.rotation.setFrom(Quaternion.axisAngle(Vector3(1, 0, 0), math.pi));
    }
    beam.scale.setFrom(Vector3(1, length, 1));
    _spawnTransient(beam, ttl: 0.32);
    tweens.addScalar(
      ScalarTween(
        from: 1.0,
        to: 0.0,
        duration: 0.32,
        apply: (a) => material.albedoColor = beamColor.withValues(alpha: a),
      ),
    );

    if (cyber) {
      // 内芯：更细的品红光束，稍晚淡出，形成双色「能量束」。
      final coreMat = UnlitMaterial(albedoColor: CyberPalette.magenta);
      final core = MeshComponent(
        mesh: CylinderMesh(
          radius: 0.035,
          height: 1,
          segments: 8,
          material: coreMat,
        ),
        position: (from + to) / 2,
      );
      if (axis.length > 1e-4) {
        core.rotation.setFrom(Quaternion.axisAngle(axis.normalized(), angle));
      } else if (d.y < 0) {
        core.rotation.setFrom(Quaternion.axisAngle(Vector3(1, 0, 0), math.pi));
      }
      core.scale.setFrom(Vector3(1, length, 1));
      _spawnTransient(core, ttl: 0.42);
      tweens.addScalar(
        ScalarTween(
          from: 1.0,
          to: 0.0,
          duration: 0.42,
          apply: (a) =>
              coreMat.albedoColor = CyberPalette.magenta.withValues(alpha: a),
        ),
      );
      // 沿束撒少量细粒（每 0.6 世界单位一个，最多 12 个）。
      final steps = math.min(12, (length / 0.6).ceil());
      for (var i = 1; i < steps; i++) {
        particles.trail(
          origin: from + dir * (i / steps),
          color: CyberPalette.cyan,
          size: 0.06,
          life: 0.35,
        );
      }
    }
  }

  /// 命中爆发（攻击命中点 / 破坏点）。
  void playImpactVfx(Vector3 at, {ui.Color? color}) {
    final cyber = CyberSkin.isOn;
    final impactColor =
        color ?? (cyber ? CyberPalette.impact : CyberPalette.classicImpact);
    particles.burst(
      origin: at,
      color: impactColor,
      count: cyber ? 44 : 30,
      speed: cyber ? 4.0 : 3.4,
      life: 0.7,
      size: 0.11,
    );
    if (cyber) {
      // 异色细粒：青色上冲，模拟能量溅射。
      particles.burst(
        origin: at,
        color: CyberPalette.cyan,
        count: 12,
        speed: 2.0,
        upBias: 1.2,
        life: 0.5,
        size: 0.07,
      );
      // 品红外圈闪光：比白核心更大、更慢淡出。
      final auraMat = UnlitMaterial(albedoColor: CyberPalette.magenta);
      final aura = MeshComponent(
        mesh: PlaneMesh(size: Vector2(1, 1), material: auraMat),
        position: at.clone(),
        rotation: Quaternion.euler(0, 1.5707963, 0),
      );
      _spawnTransient(aura, ttl: 0.30);
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(0.3),
          to: Vector3.all(2.8),
          duration: 0.30,
          ease: easeOutCubic,
          apply: (v) => aura.scale.setFrom(v),
        ),
      );
      tweens.addScalar(
        ScalarTween(
          from: 0.8,
          to: 0.0,
          duration: 0.30,
          apply: (a) =>
              auraMat.albedoColor = CyberPalette.magenta.withValues(alpha: a),
        ),
      );
    }
    // 命中闪光：瞬放的大平面
    final flashMaterial = UnlitMaterial(
      albedoColor: const ui.Color(0xFFFFFFFF),
    );
    final flash = MeshComponent(
      mesh: PlaneMesh(size: Vector2(1, 1), material: flashMaterial),
      position: at.clone(),
      rotation: Quaternion.euler(0, 1.5707963, 0),
    );
    _spawnTransient(flash, ttl: 0.18);
    tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.2),
        to: Vector3.all(cyber ? 2.1 : 1.8),
        duration: 0.18,
        ease: easeOutCubic,
        apply: (v) => flash.scale.setFrom(v),
      ),
    );
    tweens.addScalar(
      ScalarTween(
        from: 0.95,
        to: 0.0,
        duration: 0.18,
        apply: (a) => flashMaterial.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );
  }
}
