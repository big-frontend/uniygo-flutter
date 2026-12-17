import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../util/tween_3d.dart';
import '../../vfx/ring_mesh.dart';
import '../../vfx/vfx_runtime.dart';

/// 场地区域自身动效：盖放卡换位脉冲与送墓落地清白闪光。
///
/// 通过共享 [VfxRuntime] 生成临时圆环/亮片与粒子；跨区飞牌归飞牌回放。
class ZoneEffects {
  ZoneEffects();

  /// 盖放卡换位：单槽压顶脉冲 + 淡紫粒子。
  void playSetCardShuffle(Vector3 at) {
    final vfx = VfxRuntime.instance;
    if (!vfx.isConfigured) return;
    final mat = UnlitMaterial(albedoColor: const ui.Color(0xFFE9FBFF));
    final plate = MeshComponent(
      mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
      position: at + Vector3(0, 0.05, 0),
    );
    vfx.spawnTransient(plate, ttl: 0.28);
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.0,
        to: 1.0,
        duration: 0.28 * 0.4,
        ease: easeOutCubic,
        apply: (a) => mat.albedoColor = const ui.Color(
          0xFFE9FBFF,
        ).withValues(alpha: a * 0.85),
        onComplete: () {
          vfx.tweens.addScalar(
            ScalarTween(
              from: 1.0,
              to: 0.0,
              duration: 0.28 * 0.6,
              apply: (a) => mat.albedoColor = const ui.Color(
                0xFFE9FBFF,
              ).withValues(alpha: a * 0.85),
            ),
          );
        },
      ),
    );
    vfx.tweens.addVector(
      Vector3Tween(
        from: at + Vector3(0, 0.06, 0),
        to: at + Vector3(0, 0.032, 0),
        duration: 0.28,
        ease: easeOutCubic,
        apply: (v) => plate.position.setFrom(v),
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.12, 0),
      color: const ui.Color(0xFFD9C7FF),
      count: 8,
      speed: 1.1,
      life: 0.45,
    );
  }

  /// 送墓落地：清白闪亮（贴地扩散白环 + 竖直白光片 + 白色粒子）。
  void playGraveLanding(Vector3 at) {
    final vfx = VfxRuntime.instance;
    if (!vfx.isConfigured) return;
    final ringMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final ring = MeshComponent(
      mesh: RingMesh(innerRadius: 0.16, outerRadius: 0.24, material: ringMat),
      position: at + Vector3(0, 0.03, 0),
    );
    vfx.spawnTransient(ring, ttl: 0.34);
    vfx.tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.4),
        to: Vector3.all(2.6),
        duration: 0.34,
        ease: easeOutCubic,
        apply: (v) => ring.scale.setFrom(v),
      ),
    );
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.95,
        to: 0.0,
        duration: 0.34,
        apply: (a) => ringMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );
    final flashMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final flash = MeshComponent(
      mesh: PlaneMesh(size: Vector2(1, 1), material: flashMat),
      position: at + Vector3(0, 0.12, 0),
      rotation: Quaternion.euler(0, 1.5707963, 0),
    );
    vfx.spawnTransient(flash, ttl: 0.22);
    vfx.tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.25),
        to: Vector3.all(1.5),
        duration: 0.22,
        ease: easeOutCubic,
        apply: (v) => flash.scale.setFrom(v),
      ),
    );
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0.9,
        to: 0.0,
        duration: 0.22,
        apply: (a) => flashMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.1, 0),
      color: const ui.Color(0xFFE9FBFF),
      count: 18,
      speed: 2.4,
      life: 0.45,
      size: 0.08,
    );
  }
}
