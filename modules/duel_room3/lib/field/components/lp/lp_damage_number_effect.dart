import 'dart:math' as math;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import '../../../theme/cyber_skin.dart';
import '../../util/tween_3d.dart';
import '../../vfx/digit_atlas.dart';
import '../../vfx/vfx_runtime.dart';

/// LP 侧伤害/回复飘字动效：生成数字卡面 mesh、补间上飘淡出并逐帧做 billboard。
///
/// 仅负责伤害数字池与更新，不持有其他业务组件；通过 [VfxRuntime] 挂瞬态。
class LpDamageNumberEffect {
  LpDamageNumberEffect();
  final List<MeshComponent> _digitPool = [];

  TweenEngine3D get tweens => VfxRuntime.instance.tweens;

  void play(Vector3 at, int amount, {bool heal = false}) {
    if (!VfxRuntime.instance.isConfigured) return;
    final runtime = VfxRuntime.instance;
    final text = (heal ? '+' : '-') + amount.abs().toString();
    final cyber = CyberSkin.isOn;
    final color = heal
        ? (cyber ? CyberPalette.heal : CyberPalette.classicHeal)
        : (cyber ? CyberPalette.danger : CyberPalette.classicDanger);
    final chars = text.split('');
    final startX = at.x - (chars.length - 1) * 0.14;
    for (var i = 0; i < chars.length; i++) {
      final texture = DigitAtlas.instance.glyph(chars[i]);
      if (texture == null) continue;
      final material = UnlitMaterial(albedoTexture: texture);
      final digit = MeshComponent(
        mesh: PlaneMesh(size: Vector2(0.5, 0.68), material: material),
        position: Vector3(startX + i * 0.28, at.y + 0.9, at.z),
        rotation: Quaternion.euler(0, 1.5707963, 0),
      );
      _digitPool.add(digit);
      // ttl 到期时连引用一起移除（否则 _digitPool 只进不出，
      // update 每帧对全部历史数字做 billboard 计算）。
      runtime.spawnTransient(
        digit,
        ttl: 1.0 + i * 0.05,
        onDone: () => _digitPool.remove(digit),
      );
      final basePos = digit.position.clone();
      final delay = i * 0.05;
      tweens.addScalar(
        ScalarTween(
          from: 0,
          to: 1,
          duration: 1.0,
          apply: (t) {
            digit.position.setFrom(basePos + Vector3(0, t * 0.9, 0));
            final alpha = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3);
            material.albedoColor = color.withValues(
              alpha: alpha.clamp(0.0, 1.0),
            );
          },
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(0.01),
          to: Vector3.all(0.55),
          duration: 0.25 + delay,
          ease: easeOutBack,
          apply: (v) => digit.scale.setFrom(v),
        ),
      );
    }
  }

  /// 伤害/回复数字 billboard：面向相机。
  void update() {
    if (!VfxRuntime.instance.isConfigured) return;
    final camPos = VfxRuntime.instance.camera.position;
    for (final digit in _digitPool) {
      final toCam = camPos - digit.position;
      final dist = toCam.length;
      if (dist > 1e-4) {
        final yaw = math.atan2(toCam.x, toCam.z);
        final pitch = -math.asin((toCam.y / dist).clamp(-1.0, 1.0));
        digit.rotation.setFrom(Quaternion.euler(yaw, 1.5707963 + pitch, 0));
      }
    }
  }
}
