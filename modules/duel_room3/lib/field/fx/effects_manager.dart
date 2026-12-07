import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:biz/duel/models/summon_effect_event.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../models/field_layout.dart';

import '../util/card_texture_cache.dart';
import '../util/tween_3d.dart';
import 'digit_atlas.dart';
import 'particle_system_3d.dart';
import 'ring_mesh.dart';

const _classicSummonColors = {
  SummonEffectType.normal: ui.Color(0xFFFFD75A),
  SummonEffectType.special: ui.Color(0xFFFF8C42),
  SummonEffectType.flip: ui.Color(0xFF7CFF6B),
  SummonEffectType.set: ui.Color(0xFF9AA4B8),
  SummonEffectType.ritual: ui.Color(0xFF5AA8FF),
  SummonEffectType.fusion: ui.Color(0xFFB45AFF),
  SummonEffectType.synchro: ui.Color(0xFFF2F2F2),
  SummonEffectType.xyz: ui.Color(0xFFFFE08A),
  SummonEffectType.link: ui.Color(0xFF37E2FF),
};

/// 赛博皮肤召唤色：提高饱和度，并把 XYZ / Link 换成品红 / 亮青。
const _cyberSummonColors = {
  SummonEffectType.normal: ui.Color(0xFFFFC93C),
  SummonEffectType.special: ui.Color(0xFFFF5A2E),
  SummonEffectType.flip: CyberPalette.acid,
  SummonEffectType.set: ui.Color(0xFF6C7AA8),
  SummonEffectType.ritual: ui.Color(0xFF4D7CFF),
  SummonEffectType.fusion: CyberPalette.violet,
  SummonEffectType.synchro: ui.Color(0xFFE6FBFF),
  SummonEffectType.xyz: CyberPalette.magenta,
  SummonEffectType.link: CyberPalette.cyan,
};

/// 效果总控：召唤门/光柱、攻击光束、伤害数字、抽牌飞牌、破坏爆发。
///
/// 所有效果组件生命周期由本管理器托管（播完自动移除）。
class EffectsManager extends Component3D {
  EffectsManager({required CameraComponent3D camera})
    : particles = ParticleSystem3D(camera: camera);

  final ParticleSystem3D particles;
  final TweenEngine3D tweens = TweenEngine3D();

  /// 存活的临时效果组件（到期移除）。
  final List<Component3D> _transient = [];

  @override
  Future<void> onLoad() async {
    await DigitAtlas.instance.ensureBaked();
    await add(particles);
  }

  // ───────────────────────── 召唤 ─────────────────────────

  /// 在 [at]（地砖中心，y=0 平面）播放召唤特效：召唤门圆环 + 光柱 + 粒子爆发。
  void playSummonFx(Vector3 at, SummonEffectType fx) {
    final cyber = CyberSkin.isOn;
    final color = (cyber ? _cyberSummonColors : _classicSummonColors)[fx]!;
    if (fx == SummonEffectType.set) {
      // 盖放：低调的一圈涟漪粒子
      particles.burst(
        origin: at + Vector3(0, 0.15, 0),
        color: color,
        count: cyber ? 16 : 10,
        speed: cyber ? 1.6 : 1.2,
        life: 0.5,
      );
      return;
    }
    // 召唤门：圆环自转 + 放大 + 渐隐
    final ringMaterial = UnlitMaterial(albedoColor: color);
    final ring = MeshComponent(
      mesh: RingMesh(
        innerRadius: 0.55,
        outerRadius: 0.78,
        material: ringMaterial,
      ),
      position: at + Vector3(0, 0.06, 0),
    );
    _spawnTransient(ring, ttl: 0.9);
    tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.3),
        to: Vector3.all(1.6),
        duration: 0.9,
        ease: easeOutCubic,
        apply: (v) => ring.scale.setFrom(v),
      ),
    );
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 6.0,
        duration: 0.9,
        apply: (v) => ring.rotation.setFrom(Quaternion.euler(v, 0, 0)),
      ),
    );
    tweens.addScalar(
      ScalarTween(
        from: 1.0,
        to: 0.0,
        duration: 0.9,
        apply: (a) => ringMaterial.albedoColor = color.withValues(alpha: a),
      ),
    );
    // 光柱：细圆柱拔起后渐隐
    final beamMaterial = UnlitMaterial(albedoColor: color);
    final beam = MeshComponent(
      mesh: CylinderMesh(
        radius: 0.34,
        height: 1,
        segments: 24,
        material: beamMaterial,
      ),
      position: at + Vector3(0, 0.5, 0),
    );
    _spawnTransient(beam, ttl: 0.75);
    tweens.addScalar(
      ScalarTween(
        from: 0.01,
        to: 3.4,
        duration: 0.28,
        ease: easeOutCubic,
        apply: (v) {
          beam.scale.setFrom(Vector3(1, v, 1));
          beam.position.setFrom(at + Vector3(0, v / 2, 0));
        },
        onComplete: () {
          tweens.addScalar(
            ScalarTween(
              from: 1.0,
              to: 0.0,
              duration: 0.4,
              apply: (a) =>
                  beamMaterial.albedoColor = color.withValues(alpha: a),
            ),
          );
        },
      ),
    );
    if (cyber) {
      // 第二层召唤门：更大、反向自转的品红外环，与主环构成双层符文门。
      final outerMat = UnlitMaterial(albedoColor: CyberPalette.magenta);
      final outerRing = MeshComponent(
        mesh: RingMesh(
          innerRadius: 0.92,
          outerRadius: 1.02,
          material: outerMat,
        ),
        position: at + Vector3(0, 0.05, 0),
      );
      _spawnTransient(outerRing, ttl: 1.05);
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(0.25),
          to: Vector3.all(1.9),
          duration: 1.05,
          ease: easeOutCubic,
          apply: (v) => outerRing.scale.setFrom(v),
        ),
      );
      tweens.addScalar(
        ScalarTween(
          from: 0,
          to: -7.0,
          duration: 1.05,
          apply: (v) => outerRing.rotation.setFrom(Quaternion.euler(v, 0, 0)),
        ),
      );
      tweens.addScalar(
        ScalarTween(
          from: 1.0,
          to: 0.0,
          duration: 1.05,
          apply: (a) =>
              outerMat.albedoColor = CyberPalette.magenta.withValues(alpha: a),
        ),
      );

      // 地面冲击波：贴地快速扩散的薄环。
      final shockMat = UnlitMaterial(albedoColor: CyberPalette.cyan);
      final shock = MeshComponent(
        mesh: RingMesh(
          innerRadius: 0.30,
          outerRadius: 0.42,
          material: shockMat,
        ),
        position: at + Vector3(0, 0.035, 0),
      );
      _spawnTransient(shock, ttl: 0.55);
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(0.5),
          to: Vector3.all(4.2),
          duration: 0.55,
          ease: easeOutCubic,
          apply: (v) => shock.scale.setFrom(v),
        ),
      );
      tweens.addScalar(
        ScalarTween(
          from: 0.95,
          to: 0.0,
          duration: 0.55,
          apply: (a) =>
              shockMat.albedoColor = CyberPalette.cyan.withValues(alpha: a),
        ),
      );

      // 副光柱：更细更高、错峰拔起，主副光柱形成双色拔剑感。
      final subMat = UnlitMaterial(albedoColor: CyberPalette.magenta);
      final subBeam = MeshComponent(
        mesh: CylinderMesh(
          radius: 0.14,
          height: 1,
          segments: 16,
          material: subMat,
        ),
        position: at + Vector3(0, 0.5, 0),
      );
      _spawnTransient(subBeam, ttl: 0.85);
      tweens.addScalar(
        ScalarTween(
          from: 0.01,
          to: 4.2,
          duration: 0.38,
          ease: easeOutCubic,
          apply: (v) {
            subBeam.scale.setFrom(Vector3(1, v, 1));
            subBeam.position.setFrom(at + Vector3(0, v / 2, 0));
          },
          onComplete: () {
            tweens.addScalar(
              ScalarTween(
                from: 1.0,
                to: 0.0,
                duration: 0.42,
                apply: (a) => subMat.albedoColor = CyberPalette.magenta
                    .withValues(alpha: a),
              ),
            );
          },
        ),
      );
    }

    // 粒子爆发（池上限 260，分层不堆量：主色 + 少量异色细粒）
    particles.burst(
      origin: at + Vector3(0, 0.4, 0),
      color: color,
      count: cyber ? 46 : 34,
      speed: cyber ? 3.6 : 3.0,
      life: cyber ? 1.1 : 0.9,
    );
    if (cyber) {
      particles.burst(
        origin: at + Vector3(0, 0.7, 0),
        color: CyberPalette.cyan,
        count: 14,
        speed: 2.2,
        upBias: 1.1,
        life: 0.8,
        size: 0.06,
      );
    }
  }

  // ───────────────────────── 攻击 ─────────────────────────

  /// 攻击光束（高攻怪追加）：从 [from] 到 [to] 的瞬时圆柱光束。
  void playBeamFx(Vector3 from, Vector3 to, {ui.Color? color}) {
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
  void playImpactFx(Vector3 at, {ui.Color? color}) {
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

  // ───────────────────────── 离场落点 ─────────────────────────

  /// 送墓落地：**清白闪亮**（设计稿 `03 动效时间轴` 第 02 行）。
  ///
  /// 卡片抛物线落地的那一下给三件套：贴地扩散的白环 + 竖直白光片 +
  /// 少量白色粒子。用纯白而非调色板的青，是因为设计稿写的是「清白」，
  /// 和命中爆发的暖白/品红要能区分开。
  void playGraveLanding(Vector3 at) {
    // 贴地白环
    final ringMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final ring = MeshComponent(
      mesh: RingMesh(innerRadius: 0.16, outerRadius: 0.24, material: ringMat),
      position: at + Vector3(0, 0.03, 0),
    );
    _spawnTransient(ring, ttl: 0.34);
    tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.4),
        to: Vector3.all(2.6),
        duration: 0.34,
        ease: easeOutCubic,
        apply: (v) => ring.scale.setFrom(v),
      ),
    );
    tweens.addScalar(
      ScalarTween(
        from: 0.95,
        to: 0.0,
        duration: 0.34,
        apply: (a) => ringMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );

    // 竖直白光片（面向相机，短促一闪）
    final flashMat = UnlitMaterial(albedoColor: const ui.Color(0xFFFFFFFF));
    final flash = MeshComponent(
      mesh: PlaneMesh(size: Vector2(1, 1), material: flashMat),
      position: at + Vector3(0, 0.12, 0),
      rotation: Quaternion.euler(0, 1.5707963, 0),
    );
    _spawnTransient(flash, ttl: 0.22);
    tweens.addVector(
      Vector3Tween(
        from: Vector3.all(0.25),
        to: Vector3.all(1.5),
        duration: 0.22,
        ease: easeOutCubic,
        apply: (v) => flash.scale.setFrom(v),
      ),
    );
    tweens.addScalar(
      ScalarTween(
        from: 0.9,
        to: 0.0,
        duration: 0.22,
        apply: (a) => flashMat.albedoColor = const ui.Color(
          0xFFFFFFFF,
        ).withValues(alpha: a),
      ),
    );

    particles.burst(
      origin: at + Vector3(0, 0.1, 0),
      color: const ui.Color(0xFFE9FBFF),
      count: 18,
      speed: 2.4,
      life: 0.45,
      size: 0.08,
    );
  }

  /// 卡组顶下压：**280ms** 的压顶脉冲（设计稿 `03 动效时间轴` 第 09 行
  /// 「卡组顶 280 ms」）。
  ///
  /// 卡组是侧区的一摞卡，没有单独的立牌可动，所以用"卡组顶亮一下再压暗"
  /// 表达「一张卡被放回去/被洗进去了」。
  void playDeckTopPulse(Vector3 at) {
    final mat = UnlitMaterial(albedoColor: const ui.Color(0xFFE9FBFF));
    final plate = MeshComponent(
      mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
      // 平铺在牌堆顶上：牌堆本来就是躺着的一摞，亮片也必须躺着——
      // 立成面向相机的竖片会像凭空插了一块牌子。
      position: at + Vector3(0, 0.05, 0),
    );
    _spawnTransient(plate, ttl: 0.28);
    // 先亮起再压暗：0→1 用 40% 时长，1→0 用剩下 60%。
    tweens.addScalar(
      ScalarTween(
        from: 0.0,
        to: 1.0,
        duration: 0.28 * 0.4,
        ease: easeOutCubic,
        apply: (a) => mat.albedoColor = const ui.Color(
          0xFFE9FBFF,
        ).withValues(alpha: a * 0.85),
        onComplete: () {
          tweens.addScalar(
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
    // 压顶同时轻微下压，读起来像"一张卡按回牌堆"。
    tweens.addVector(
      Vector3Tween(
        from: at + Vector3(0, 0.06, 0),
        to: at + Vector3(0, 0.032, 0),
        duration: 0.28,
        ease: easeOutCubic,
        apply: (v) => plate.position.setFrom(v),
      ),
    );
  }

  // ───────────────────────── 洗牌 ─────────────────────────

  /// 卡堆抖动：**280ms** 的阻尼横向抖动（设计稿 `03 动效时间轴`
  /// 第 09 行「切洗 · 卡堆抖动 280ms」）。
  ///
  /// 与 [playDeckTopPulse] 分开：那个是「一张卡被压回牌堆」的单次压顶，
  /// 这个是「整摞牌被洗」的连续抖。牌堆在场地里只有一块侧区面板、没有
  /// 实体网格，所以抖的是一张临时卡背——配合粒子爆发读起来就是洗牌。
  Future<void> playDeckShuffle(Vector3 at) async {
    final back = await CardTextureCache.instance.cardBack();
    final mat = UnlitMaterial(albedoTexture: back);
    // 平铺在牌堆顶：抖的是一张**躺着**的卡背，沿桌面左右搓 + 绕 Y 小幅
    // 摆动。立牌时代那张竖片绕 X 侧倾，俯视机位看着像一块晃动的广告牌。
    final base = at + Vector3(0, 0.05, 0);
    final plate = MeshComponent(
      mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
      position: base,
    );
    _spawnTransient(plate, ttl: 0.30);
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: 0.28,
        apply: (t) {
          // 阻尼正弦：7 个半周期，振幅随进度线性衰减到 0。
          final damp = 1 - t;
          final dx = math.sin(t * math.pi * 7) * 0.06 * damp;
          plate.position.setFrom(base + Vector3(dx, 0, 0));
          plate.rotation.setFrom(Quaternion.euler(dx * 1.6, 0, 0));
          final s = 1 + math.sin(t * math.pi) * 0.06;
          plate.scale.setFrom(Vector3.all(s));
        },
      ),
    );
  }

  // ───────────────────────── 伤害数字 ─────────────────────────

  final List<MeshComponent> _digitPool = [];

  /// 在 [at] 上方飘出伤害/回复数字（billboard 由 update 驱动朝向相机）。
  void playDamageNumber(Vector3 at, int amount, {bool heal = false}) {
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
      _spawnTransient(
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

  // ───────────────────────── 抽牌飞牌 ─────────────────────────

  /// 抽牌三段式演出（MDPro3 风格）：
  /// 1) 从牌组弹起（上升 + 放大）
  /// 2) 悬停轻弹：[faceCode] 非空（明牌/己方抽牌）时**起飞前就换成卡图**，
  ///    平躺的卡面朝向相机，不需要翻牌动作
  /// 3) 弧线滑向手牌方向 + 粒子拖尾，末端缩小消失
  ///
  /// 时长按设计稿 `03 动效时间轴`：
  /// - 第 03 行「A→B 入手」**320ms**（[duration] 默认值）
  /// - 第 08 行「开场 5 张飞入」**每张 400ms**、**阶梯 80ms**（[stagger]）
  ///
  /// 三段按 30% / 25% / 45% 切分 [duration]，改动只有一处。
  /// 各阶段通过 onComplete 链式调度（TweenEngine 的补间并行执行，
  /// 并行写同一属性会互相覆盖）。
  Future<void> playDrawFlight(
    Vector3 from, {
    required bool toSelf,
    int index = 0,
    int? faceCode,
    double duration = 0.32,
    double stagger = 0.08,
    Vector3? targetOverride,
  }) async {
    final back = await CardTextureCache.instance.cardBack();
    final material = UnlitMaterial(albedoTexture: back);
    // 平铺卡：整段飞行都**躺在场地平面里**，不再立成面向相机的竖片。
    // 明牌直接把纹理换成卡图——卡平躺时卡面本来就朝着相机，
    // 不需要"翻过来"这一下（绕 Y 只是原地打转，绕 X 转 180° 会把卡图转倒）。
    final card = MeshComponent(
      mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: material),
      position: from + Vector3(0, 0.08, 0),
      scale: Vector3.all(0.3),
    );
    if (faceCode != null) {
      CardTextureCache.instance.ensure(faceCode, (texture) {
        material.albedoTexture = texture;
      });
    }
    // 悬停点：牌组上方，略偏场心（朝镜头方向）。
    // 平铺卡的抬升不用像立牌那么高（立牌要整个卡面露出来），
    // 0.85/0.55 已经能读出"被抽起来"的层次。
    final lift = toSelf ? 0.85 : 0.55;
    final hover = from + Vector3(-from.x * 0.25, lift, -from.z * 0.25);
    // 手牌方向终点：己方落进底部手牌扇形，对方落进顶部手牌扇形
    // （[Field3DLayout.handFanBase] 由默认机位反投影得到）。
    // [targetOverride] 用于多张连抽（08 行开场 5 张）：调用方按手牌扇形
    // 几何给出每张各自的槽位，避免 5 张牌全叠在同一个点消失。
    final target = targetOverride ?? Field3DLayout.handFanBase(self: toSelf);
    final delay = index * stagger;
    // 三段按总时长切分：弹起 30% / 悬停 25% / 滑入 45%
    final rise = duration * 0.30;
    final flip = duration * 0.25;
    final slide = duration * 0.45;
    _spawnTransient(card, ttl: delay + duration + 0.05);

    /// 阶段 3：滑向手牌 + 拖尾 + 缩小。
    void startSlide() {
      tweens.addVector(
        Vector3Tween(
          from: card.position.clone(),
          to: target,
          duration: slide,
          arcHeight: 0.5,
          ease: easeInOutCubic,
          apply: (v) {
            card.position.setFrom(v);
            particles.trail(
              origin: v,
              color: CyberSkin.isOn
                  ? CyberPalette.cyan
                  : CyberPalette.classicBeam,
            );
            if (CyberSkin.isOn) {
              particles.trail(
                origin: v,
                color: CyberPalette.magenta,
                size: 0.05,
                life: 0.3,
              );
            }
          },
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(1.0),
          to: Vector3.all(0.4),
          duration: slide,
          apply: (v) => card.scale.setFrom(v),
        ),
      );
    }

    _after(delay, () {
      // 阶段 1：弹起（位移与放大**并行**，不能被 onComplete 串成两段）
      tweens.addVector(
        Vector3Tween(
          from: card.position.clone(),
          to: hover,
          duration: rise,
          ease: easeOutCubic,
          apply: (v) => card.position.setFrom(v),
          onComplete: () {
            // 阶段 2：悬停轻弹（放大 10% 再回 1.0），填住 25% 的节拍。
            tweens.addVector(
              Vector3Tween(
                from: Vector3.all(1.0),
                to: Vector3.all(1.10),
                duration: flip * 0.5,
                ease: easeOutCubic,
                apply: (v) => card.scale.setFrom(v),
                onComplete: () {
                  tweens.addVector(
                    Vector3Tween(
                      from: Vector3.all(1.10),
                      to: Vector3.all(1.0),
                      duration: flip * 0.5,
                      ease: easeInOutCubic,
                      apply: (v) => card.scale.setFrom(v),
                      onComplete: startSlide,
                    ),
                  );
                },
              ),
            );
          },
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(0.3),
          to: Vector3.all(1.0),
          duration: rise,
          ease: easeOutBack,
          apply: (v) => card.scale.setFrom(v),
        ),
      );
    });
  }

  /// 延迟 [delay] 秒后执行 [fn]（借道补间引擎的空标量补间）。
  void _after(double delay, void Function() fn) {
    if (delay <= 0) {
      fn();
      return;
    }
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: delay,
        apply: (_) {},
        onComplete: fn,
      ),
    );
  }

  // ───────────────────────── 内部 ─────────────────────────

  void _spawnTransient(
    Component3D component, {
    required double ttl,
    void Function()? onDone,
  }) {
    _transient.add(component);
    add(component);
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: ttl,
        apply: (_) {},
        onComplete: () {
          component.removeFromParent();
          _transient.remove(component);
          onDone?.call();
        },
      ),
    );
  }

  @override
  void update(double dt) {
    tweens.tick(dt);
    // 伤害数字 billboard：面向相机
    final camPos = _cameraPosition;
    if (camPos != null) {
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

  Vector3? _cameraPosition;

  /// 由 Game 每帧提供相机位置（伤害数字 billboard 用）。
  set cameraPosition(Vector3 value) => _cameraPosition = value;
}
