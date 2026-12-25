import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../util/tween_3d.dart';
import '../../vfx/vfx_runtime.dart';

/// 牌堆自身动效集合：洗切 riffle 与卡组顶压顶脉冲。
///
/// 通过共享 [VfxRuntime] 生成临时卡背/亮片与粒子；
/// 跨区域飞牌等联动动效不属于此类。
class PileEffects {
  PileEffects();

  /// 卡组洗牌：上下两摞卡背分开、交叉落下、尾段淡出 + 起手粒子。
  static const int shuffleCards = 6;
  static const double shuffleDuration = 0.55;

  Future<void> playShuffle(Vector3 at, {int cardCount = shuffleCards}) async {
    final visibleCards = cardCount < 0 ? 0 : cardCount;
    if (visibleCards <= 0) return;
    final vfx = VfxRuntime.instance;
    if (!vfx.isConfigured) return;
    final back = await AstralSleeve.texture();
    final mats = <UnlitMaterial>[];
    final plates = <MeshComponent>[];
    final starts = <Vector3>[];
    for (var i = 0; i < visibleCards; i++) {
      final mat = UnlitMaterial(albedoTexture: back);
      mats.add(mat);
      final base = at + Vector3(0, 0.045 + 0.006 * i, 0);
      final plate = MeshComponent(
        mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
        position: base,
      );
      vfx.spawnTransient(plate, ttl: shuffleDuration + 0.08);
      plates.add(plate);
      starts.add(base);
    }
    vfx.tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: shuffleDuration,
        apply: (t) {
          final split = (t / 0.4).clamp(0.0, 1.0);
          final cross = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
          for (var i = 0; i < plates.length; i++) {
            final plate = plates[i];
            final dir = i.isEven ? -1.0 : 1.0;
            final dz = dir * 0.12 * split - dir * 0.26 * cross;
            final lift =
                math.sin(split * math.pi) * 0.035 +
                math.sin(cross * math.pi) * 0.10 * (i.isEven ? 1.0 : 0.75);
            plate.position.setFrom(starts[i] + Vector3(0, lift, dz));
            plate.rotation.setFrom(
              Quaternion.euler(0, dir * 0.16 * math.sin(t * math.pi), 0),
            );
          }
          if (t > 0.78) {
            final a = 1 - (t - 0.78) / 0.22;
            for (final mat in mats) {
              mat.albedoColor = const ui.Color(0xFFFFFFFF).withValues(alpha: a);
            }
          }
        },
      ),
    );
    vfx.particles.burst(
      origin: at + Vector3(0, 0.16, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
    );
  }

  /// 卡组顶下压：280ms 压顶脉冲（亮片平铺在牌堆顶，先亮起再压暗并下压）。
  void playDeckTopPulse(Vector3 at) {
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
  }
}
