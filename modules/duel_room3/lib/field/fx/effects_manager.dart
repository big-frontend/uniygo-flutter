import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:biz/duel/models/lp_change_event.dart';
import 'package:biz/duel/models/summon_effect_event.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../models/field_layout.dart';

import '../util/card_texture_cache.dart';
import '../util/tween_3d.dart';
import 'digit_atlas.dart';
import 'lp_toast_feed.dart';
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

/// 效果总控：召唤门/光柱、攻击光束、伤害数字、飞牌（抽牌/移牌）、破坏爆发。
///
/// 所有效果组件生命周期由本管理器托管（播完自动移除）。
class EffectsManager extends Component3D {
  EffectsManager({required this.camera})
    : particles = ParticleSystem3D(camera: camera);

  final CameraComponent3D camera;
  final ParticleSystem3D particles;
  final TweenEngine3D tweens = TweenEngine3D();

  /// 存活的临时效果组件（到期移除）。
  final List<Component3D> _transient = [];

  /// 飞行中的卡面（只用于逐帧做「卡图上边朝屏幕上方」的 yaw）。
  final List<_FlightVisual> _flightVisuals = [];

  /// LP 飘字层：由本管理器持有，随特效总控一起装配/销毁。
  _LpToastLayer? _lpToast;
  final List<LpChangeEvent> _pendingLpChanges = [];

  /// 两块 LP 牌面的锚点。正式对局在玩家名牌建好后调用一次。
  void setupLpToast({
    required Vector3 selfAnchor,
    required Vector3 oppAnchor,
    int selfPlayer = 0,
  }) {
    if (_lpToast != null) return;
    final layer = _LpToastLayer(
      camera: camera,
      selfAnchor: selfAnchor,
      oppAnchor: oppAnchor,
      selfPlayer: selfPlayer,
    );
    _lpToast = layer;
    add(layer);
    for (final event in _pendingLpChanges) {
      layer.show(event);
    }
    _pendingLpChanges.clear();
  }

  /// 显示一条 LP 变动飘字。装配完成前先缓存，避免进房首帧丢事件。
  void showLpChange(LpChangeEvent event) {
    final layer = _lpToast;
    if (layer == null) {
      _pendingLpChanges.add(event);
      return;
    }
    layer.show(event);
  }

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

  // ───────────────────────── 飞牌（抽牌 / 任意 A→B 移动）─────────────────────────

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
  /// 一张卡从 [from] 飞到 [to] 的三段式演出。
  ///
  /// 抽牌、回手、上场等所有「A 到 B」的瞬时飞牌共用这一条实现：
  /// 弹起 30% -> 悬停 25% -> 弧线滑入 45%。
  ///
  /// [hover] 不传时默认朝目标方向漂 [hoverDrift] 并抬高 [hoverLift]；
  /// 抽牌需要「朝场地中心抬」时由 [playDrawFlight] 传入。
  void playCardFlight({
    required Vector3 from,
    required Vector3 to,
    int code = 0,
    bool faceDown = false,
    double duration = 0.32,
    int index = 0,
    double stagger = 0,
    double startLift = 0,
    double startScale = 1,
    Vector3? hover,
    double hoverLift = 0.30,
    double hoverDrift = 0.15,
    double hoverPulse = 0.06,
    double arcHeight = 0.6,
    double endScale = 0.55,
    bool trail = false,
    bool faceCamera = true,
    void Function()? onArrived,
  }) {
    final total = duration > 0.02 ? duration : 0.02;
    final delay = index * stagger;

    final material = UnlitMaterial(albedoColor: _flightPlaceholderColor);
    final card = MeshComponent(
      mesh: PlaneMesh(
        size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
        material: material,
      ),
      position: from + Vector3(0, startLift, 0),
      scale: Vector3.all(startScale),
    );
    final visual = _FlightVisual(card, material, faceCamera: faceCamera);
    _flightVisuals.add(visual);
    _bindFlightTexture(visual, code: code, faceDown: faceDown);

    final hoverPoint =
        hover ??
        Vector3(
          from.x + (to.x - from.x) * hoverDrift,
          from.y + hoverLift,
          from.z + (to.z - from.z) * hoverDrift,
        );
    final target = to.clone();
    final rise = total * 0.30;
    final hoverTime = total * 0.25;
    final slide = total * 0.45;

    void startSlide() {
      tweens.addVector(
        Vector3Tween(
          from: card.position.clone(),
          to: target,
          duration: slide,
          arcHeight: arcHeight,
          ease: easeInOutCubic,
          apply: (v) {
            card.position.setFrom(v);
            if (trail) _trailAt(v);
          },
          onComplete: onArrived,
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(1),
          to: Vector3.all(endScale),
          duration: slide,
          ease: easeInOutCubic,
          apply: (v) {
            if (visual.done) return;
            card.scale.setFrom(v);
          },
        ),
      );
    }

    void startHover() {
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(1),
          to: Vector3.all(1 + hoverPulse),
          duration: hoverTime * 0.5,
          ease: easeOutCubic,
          apply: (v) {
            if (visual.done) return;
            card.scale.setFrom(v);
          },
          onComplete: () {
            tweens.addVector(
              Vector3Tween(
                from: Vector3.all(1 + hoverPulse),
                to: Vector3.all(1),
                duration: hoverTime * 0.5,
                ease: easeInOutCubic,
                apply: (v) {
                  if (visual.done) return;
                  card.scale.setFrom(v);
                },
                onComplete: startSlide,
              ),
            );
          },
        ),
      );
    }

    // 先挂树再启动补间：delay=0 时 _after 会同步执行，卡必须已经在场景里。
    _spawnTransient(
      card,
      ttl: delay + total + 0.05,
      onDone: () {
        visual.done = true;
        _flightVisuals.remove(visual);
      },
    );

    _after(delay, () {
      if (visual.done) return;
      tweens.addVector(
        Vector3Tween(
          from: card.position.clone(),
          to: hoverPoint,
          duration: rise,
          ease: easeOutCubic,
          apply: (v) => card.position.setFrom(v),
          onComplete: startHover,
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: Vector3.all(startScale),
          to: Vector3.all(1),
          duration: rise,
          ease: easeOutBack,
          apply: (v) {
            if (visual.done) return;
            card.scale.setFrom(v);
          },
        ),
      );
    });
  }

  /// 抽牌飞牌：目标固定为手牌扇形，带拖尾与多张 stagger。
  ///
  /// 本质上就是 [playCardFlight] 的一次配置：起点牌组、终点手牌、
  /// 明牌换卡图、隐藏牌用卡背。
  Future<void> playDrawFlight(
    Vector3 from, {
    required bool toSelf,
    int index = 0,
    int? faceCode,
    double duration = 0.32,
    double stagger = 0.08,
    Vector3? targetOverride,
  }) async {
    final target = targetOverride ?? Field3DLayout.handFanBase(self: toSelf);
    final hover =
        from + Vector3(-from.x * 0.25, toSelf ? 0.85 : 0.55, -from.z * 0.25);
    playCardFlight(
      from: from,
      to: target,
      code: faceCode ?? 0,
      faceDown: faceCode == null,
      duration: duration,
      index: index,
      stagger: stagger,
      startLift: 0.08,
      startScale: 0.3,
      hover: hover,
      hoverPulse: 0.08,
      // 参考飞牌的弧线与收尾比例：抬得更高、落点更大，抽牌不再像
      // 一张小纸片贴地滑走。
      arcHeight: 0.6,
      endScale: 0.5,
      trail: true,
      // 抽牌也跟随相机 yaw：卡图上边始终朝屏幕上方，侧视角不会读成斜卡。
      faceCamera: true,
    );
  }

  void _trailAt(Vector3 origin) {
    particles.trail(
      origin: origin,
      color: CyberSkin.isOn ? CyberPalette.cyan : CyberPalette.classicBeam,
    );
    if (CyberSkin.isOn) {
      particles.trail(
        origin: origin,
        color: CyberPalette.magenta,
        size: 0.05,
        life: 0.3,
      );
    }
  }

  void _bindFlightTexture(
    _FlightVisual visual, {
    required int code,
    required bool faceDown,
  }) {
    void apply(ImageTexture texture, {bool fallback = false}) {
      if (visual.done) return;
      if (fallback && visual.textured) return;
      visual.textured = true;
      visual.material
        ..albedoColor = const ui.Color(0xFFFFFFFF)
        ..albedoTexture = texture;
    }

    if (!faceDown && code > 0) {
      CardTextureCache.instance.ensure(code, (texture) => apply(texture));
      CardTextureCache.instance.cardBack().then(
        (texture) => apply(texture, fallback: true),
      );
      return;
    }
    CardTextureCache.instance.cardBack().then((texture) => apply(texture));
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
      for (final visual in _flightVisuals) {
        if (visual.done || !visual.faceCamera) continue;
        final p = visual.card.position;
        final dx = camPos.x - p.x;
        final dz = camPos.z - p.z;
        if (dx.abs() < 1e-5 && dz.abs() < 1e-5) continue;
        visual.card.rotation.setFrom(
          Quaternion.euler(math.atan2(dx, dz), 0, 0),
        );
      }
    }
  }

  Vector3? _cameraPosition;

  /// 由 Game 每帧提供相机位置（伤害数字 billboard 用）。
  set cameraPosition(Vector3 value) => _cameraPosition = value;
}

/// 一次飞牌的运行时视觉：卡面 mesh + 材质 + 是否跟随相机 yaw。
class _FlightVisual {
  _FlightVisual(this.card, this.material, {required this.faceCamera});

  final MeshComponent card;
  final UnlitMaterial material;
  final bool faceCamera;

  bool done = false;
  bool textured = false;
}

/// 卡图未就绪时的占位色（与 CardComponent 的占位灰同色）。
const ui.Color _flightPlaceholderColor = ui.Color(0xFF8A93A8);

typedef _PlateKey = ({int amount, LpChangeKind kind, bool heal});

/// 内部 LP 飘字层：伤害/回复/支付/直接变值时，在受影响玩家一侧弹出
/// 一张永远面向相机的数字牌（大字号 +/- 数字 + 中文类型标签）。
///
/// 表现层拆成两半，各管一件事：
/// - [LpToastFeed] 管「哪一侧该显示什么数字」——同侧同类型 800ms 内合并
///   累加、计时重置，规则可以脱离 GPU 单测（与 room1 的 2D toast 同源）；
/// - 本组件管「怎么显示」——程序化烘焙贴图 + 弹入/停留/上飘淡出。
///
/// 为什么数字和标签烘在同一张贴图里：flame_3d 没有文本组件，一张
/// [PlaneMesh] + 一个 [UnlitMaterial] 就是全部预算。拆成「数字字形 +
/// 标签字形」要多十几个网格和材质；而中文标签本来就得整段 Paragraph
/// 排版，干脆把底板、数字、标签一次画完。
///
/// 动画（与 room1 的 `LpChangeToastComponent` 逐段一致，总 1.4s）：
/// 0 → 150ms 缩放弹入（easeOutBack）→ 停留 → 末 350ms 上飘淡出。
/// 补间走 [TweenEngine3D]：同一个引擎同时驱动两块牌面；因为引擎只能
/// 整体 clear、不能单条取消，这里用「每侧动画令牌」让被顶掉的旧补间
/// 立即失效（各组件自己的动画令牌）。
///
/// 生命周期：组件常驻，[show] 可重复调用；条目在 [LpToastFeed.lifetime]
/// 到期后由 feed 丢弃，牌面在同一帧收成不可见。
class _LpToastLayer extends Component3D {
  /// [selfAnchor] / [oppAnchor] 是两块牌面的**世界坐标**（通常放在玩家
  /// 名牌上方一点）；[selfPlayer] 是坐在 [selfAnchor] 一侧的引擎玩家编号。
  ///
  /// 为什么要显式给 selfPlayer：`DuelFieldState.myController` 不一定是 0
  ///（换边/观战时由房间决定），而构造签名里的两个锚点只区分「我方/对方」。
  /// 默认 0 覆盖绝大多数的自机在下半场的情况；换边时调用方传真实编号即可。
  _LpToastLayer({
    required this.camera,
    required this.selfAnchor,
    required this.oppAnchor,
    this.selfPlayer = 0,
  });

  final CameraComponent3D camera;

  /// 我方牌面锚点（世界坐标）。
  final Vector3 selfAnchor;

  /// 对方牌面锚点（世界坐标）。
  final Vector3 oppAnchor;

  /// 坐在 [selfAnchor] 一侧的引擎玩家编号（默认 0）。
  final int selfPlayer;

  /// 牌面世界尺寸。10:3 与烘焙画布 640×192 同比，字形不会被拉伸。
  static const double plateWidth = 1.2;
  static const double plateHeight = 0.36;

  /// 总时长：与 [LpToastFeed.lifetime] 同源。
  ///
  /// 两个时钟必须同源，否则会出现「feed 已经丢掉条目、牌面还挂在场上」
  /// 或「牌面提前淡完、条目还活着」的两头不靠。
  static const double totalDuration = LpToastFeed.lifetimeSeconds;

  /// 弹入时长（room1 的 150ms）。
  static const double scaleInDuration = 0.15;

  /// 末段上飘淡出时长（room1 的 350ms）。
  static const double fadeOutDuration = 0.35;

  /// 淡出期间上飘的世界距离（约牌面高度的 45%，读起来是"往上飘走"）。
  static const double riseHeight = 0.16;

  /// 缩放到 0 会退化矩阵；留一个极小值，视觉上等同不可见。
  static const double _minScale = 0.01;

  /// 烘焙画布尺寸（2 倍于最坏情况下的屏幕尺寸，保证字形清晰）。
  static const double _bakeW = 640;
  static const double _bakeH = 192;

  final LpToastFeed _feed = LpToastFeed();
  final TweenEngine3D _tweens = TweenEngine3D();

  /// player → 牌面（根节点固定原点，所以子节点的 position 就是世界坐标）。
  final Map<int, _LpPlate> _plates = {};

  /// player → 当前动画令牌（新事件顶掉旧补间用）。
  final Map<int, int> _animTokens = {};

  /// 已烘焙贴图（键相同直接复用，绝不每帧重建）。
  ///
  /// 不设上限：一局里出现过的 LP 变动数值是有限的小集合（通常十几个），
  /// 640×192 的 RGBA 贴图总量可以接受；真要做上限，也该和 `CardTextureCache`
  /// 一样走 LRU，而不是每帧重建。
  final Map<_PlateKey, ImageTexture> _textures = {};

  /// 烘焙中的键 → 等待挂图的回调（同一数字在两侧同时弹出时只烘一次）。
  final Map<_PlateKey, List<void Function(ImageTexture)>> _pending = {};

  bool _built = false;

  /// 摄入一条 LP 变动事件。
  ///
  /// 可重复调用：同侧同类型 800ms 内的连续事件由 feed 合并成一个累加值，
  /// 动画重新从弹入开始（对应 room1 的"计时重置"）。
  void show(LpChangeEvent event) {
    final entry = _feed.push(event);
    if (entry == null) return;
    // onLoad 还没建牌面：feed 已经记下，装配时补播，避免第一批事件
    // 在场景就绪前丢掉。
    if (!_built) return;
    _startAnimation(entry);
  }

  @override
  Future<void> onLoad() async {
    _build();
    // 装配前到达的事件：feed 已经合并好，这里按"刚弹出"补播。
    for (final entry in _feed.entries) {
      _startAnimation(entry);
    }
  }

  /// 建两块牌面（每侧一个，之后只换贴图，不再增删组件）。
  ///
  /// 根节点必须留在原点、保持单位朝向：两个子节点各自带**世界锚点**，
  /// 如果根跟着 billboard 旋转，子节点的锚点会绕原点一起转，牌面就跑到
  /// 场地外面去了。朝向由每块牌面各自在 update 里算。
  void _build() {
    for (var player = 0; player < 2; player++) {
      // 初始全透明：贴图还没烘好时不能先闪一帧白块。
      final material = UnlitMaterial(albedoColor: const ui.Color(0x00FFFFFF));
      final mesh = MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(plateWidth, plateHeight),
          material: material,
        ),
        position: _anchorFor(player),
        scale: Vector3.all(_minScale),
      );
      add(mesh);
      _plates[player] = _LpPlate(
        player: player,
        mesh: mesh,
        material: material,
      );
    }
    _built = true;
  }

  /// 玩家编号 → 牌面锚点。
  Vector3 _anchorFor(int player) =>
      player == selfPlayer ? selfAnchor : oppAnchor;

  /// 该侧弹入 + 停留 + 上飘淡出。
  void _startAnimation(LpToastEntry entry) {
    final plate = _plates[entry.player];
    if (plate == null) return;
    final token = (_animTokens[entry.player] ?? 0) + 1;
    _animTokens[entry.player] = token;
    _ensureTexture(plate, _keyFor(entry));
    // 先摆正再弹入：否则第一帧会看到牌面平躺在场地上。
    _faceCamera(plate);
    // 先把牌面压到最小：合并时旧数字的残留不会闪一帧。
    _applyVisual(plate, 0);
    _tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: totalDuration,
        // 进度线性推进：缩放/淡出在 _applyVisual 里各取一段，缓动分段做。
        ease: easeLinear,
        apply: (t) {
          // 被同侧更新的事件顶掉：旧补间立即失效（引擎不能单条取消）。
          if (_animTokens[entry.player] != token) return;
          _applyVisual(plate, t);
        },
        onComplete: () {
          if (_animTokens[entry.player] != token) return;
          _hide(plate);
        },
      ),
    );
  }

  /// t ∈ [0,1] 映射到缩放、上飘、透明度。
  void _applyVisual(_LpPlate plate, double t) {
    final elapsed = t * totalDuration;
    // 弹入：0 → 150ms，easeOutBack 允许轻微过冲。
    final pop = (elapsed / scaleInDuration).clamp(0.0, 1.0);
    final scale = _minScale + (1 - _minScale) * easeOutBack(pop);
    // 淡出：只占末 350ms，之前整段保持不透明。
    final fade =
        ((elapsed - (totalDuration - fadeOutDuration)) / fadeOutDuration).clamp(
          0.0,
          1.0,
        );
    final anchor = _anchorFor(plate.player);
    plate.visible = true;
    plate.mesh.scale.setFrom(Vector3.all(scale));
    plate.mesh.position.setFrom(
      Vector3(anchor.x, anchor.y + fade * riseHeight, anchor.z),
    );
    // 贴图没就绪时保持全透明（材质默认纹理是白块）；就绪后按动画淡出。
    final alpha = plate.textureReady ? 1 - fade : 0.0;
    plate.material.albedoColor = const ui.Color(
      0xFFFFFFFF,
    ).withValues(alpha: alpha.clamp(0.0, 1.0));
  }

  /// 收起牌面（条目到期 / 动画结束）。
  void _hide(_LpPlate plate) {
    if (!plate.visible) return;
    plate.visible = false;
    plate.mesh.scale.setFrom(Vector3.all(_minScale));
    plate.material.albedoColor = const ui.Color(0x00FFFFFF);
  }

  /// billboard：让平面正对相机，同时保证文字上边朝屏幕上方。
  ///
  /// 不要用 yaw/pitch 的欧拉角硬拼：相机带俯角时，平面的局部上方向会被
  /// 卷进去，文字会沿场地投影成斜条。这里直接按相机基向量建旋转矩阵：
  /// - 局部 +X → 相机 right
  /// - 局部 +Y（平面法线）→ 指向相机
  /// - 局部 +Z → 相机 down（因此贴图上方 -Z → 屏幕上）
  void _faceCamera(_LpPlate plate) {
    // 用**相机基**而不是「牌面到相机的连线」做 billboard。
    //
    // 后者对偏轴的牌面会让 right/down 带上水平分量，俯视时文字会被卷成
    // 斜条；这里直接取相机 forward/right/screen-up，所有牌面严格与屏幕
    // 平行，长边必然水平。
    final forward = camera.forward;
    if (forward.length2 < 1e-8) return;
    forward.normalize();
    final right = camera.right;
    if (right.length2 < 1e-8) return;
    right.normalize();
    final screenUp = right.cross(forward)..normalize();
    final normal = -forward; // 相机反方向 = 平面法线，正对镜头
    final down = -screenUp;

    // flame_3d 的 Matrix3/Quaternion 按列读取基向量：
    // 第 0 列 right、第 1 列 normal、第 2 列 down。
    final rotation = Matrix3.identity()
      ..setEntry(0, 0, right.x)
      ..setEntry(1, 0, right.y)
      ..setEntry(2, 0, right.z)
      ..setEntry(0, 1, normal.x)
      ..setEntry(1, 1, normal.y)
      ..setEntry(2, 1, normal.z)
      ..setEntry(0, 2, down.x)
      ..setEntry(1, 2, down.y)
      ..setEntry(2, 2, down.z);
    plate.mesh.rotation.setFrom(Quaternion.fromRotation(rotation));
  }

  @override
  void update(double dt) {
    // feed 先推进：条目到期后本帧就要把牌面收掉，避免多留一帧透明牌。
    final entries = _feed.tick(dt);
    _tweens.tick(dt);
    if (!_built) return;
    for (final plate in _plates.values) {
      if (entries.any((entry) => entry.player == plate.player)) {
        _faceCamera(plate);
      } else {
        _hide(plate);
      }
    }
  }

  @override
  void onRemove() {
    _tweens.clear();
    _feed.clear();
    super.onRemove();
  }

  // ───────────────────────── 贴图烘焙 ─────────────────────────

  _PlateKey _keyFor(LpToastEntry entry) => (
    amount: entry.delta.abs(),
    kind: entry.kind,
    // delta==0 时符号位没有意义（_signedText 会直接画 "0"）。
    heal: entry.delta > 0,
  );

  /// 确保牌面挂上目标键的贴图（命中缓存同步挂，否则异步烘一次）。
  void _ensureTexture(_LpPlate plate, _PlateKey key) {
    if (plate.key == key && plate.textureReady) return;
    plate.key = key;
    plate.textureReady = false;

    final cached = _textures[key];
    if (cached != null) {
      plate.material.albedoTexture = cached;
      plate.textureReady = true;
      return;
    }

    void attach(ImageTexture texture) => _attach(plate, key, texture);

    final waiters = _pending[key];
    if (waiters != null) {
      // 同一张图正在烘：排队，烘好后一起挂（两侧同时弹出时只烘一次）。
      waiters.add(attach);
      return;
    }
    _pending[key] = [attach];
    unawaited(_bake(key));
  }

  /// 烘一张贴图：深色圆角底板 + 类型色描边 + 大字号数字 + 中文标签。
  Future<void> _bake(_PlateKey key) async {
    try {
      final image = await _bakePlate(key);
      final texture = await ImageTexture.create(image);
      // ImageTexture.create 已经把像素拷进 ByteData（见 flame_3d 源码），
      // ui.Image 本身不再被引用：及时释放 native 内存，否则一局下来会攒下
      // 几十张 640×192 的位图，等 GC 回收太晚。
      image.dispose();
      _textures[key] = texture;
      final waiters =
          _pending.remove(key) ?? const <void Function(ImageTexture)>[];
      for (final waiter in waiters) {
        waiter(texture);
      }
    } catch (_) {
      // 烘焙失败（如 GPU 上下文已销毁）：清掉等待队列，下一次事件重试。
      // 这里不 rethrow：演出层的问题不该把整场对局带崩。
      _pending.remove(key);
    }
  }

  void _attach(_LpPlate plate, _PlateKey key, ImageTexture texture) {
    // 不检查 isMounted：烘焙回调可能在组件摘除之后才回来，而牌面 / 材质
    // 都是普通 Dart 对象（没有 GPU 资源可泄漏），写进已摘除的引用上无害；
    // 反过来加一道"必须已挂载"的闸，会让装配前/摘除后的烘焙全部作废。
    // 等待期间可能又来了新数值：只有牌面仍需要这张图时才挂。
    if (plate.key != key) return;
    plate.material.albedoTexture = texture;
    plate.textureReady = true;
  }

  /// 画布排版：底板 / 数字 / 标签。
  ///
  /// 为什么用 ParagraphBuilder 而不是逐个画字形：中文标签没有现成的
  /// 字形图集，而 `DigitAtlas` 只有 0-9 与 CL 前缀；整段排版同时解决
  /// 中英文混排、居中和字距，一次 drawParagraph 就够。
  Future<ui.Image> _bakePlate(_PlateKey key) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = _accentFor(key.kind);

    final rect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, _bakeW, _bakeH),
      const ui.Radius.circular(26),
    );
    // 底板：近黑深蓝（与 HUD 面板同色）+ 类型色描边。圆角外保持透明，
    // 这样淡出时牌面边缘不会糊成一个方块。
    canvas.drawRRect(rect, ui.Paint()..color = const ui.Color(0xE60A1220));
    canvas.drawRRect(
      rect,
      ui.Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    final number = _paragraph(
      _signedText(key),
      color: accent,
      fontSize: 104,
      fontWeight: ui.FontWeight.w900,
      shadows: const [ui.Shadow(color: ui.Color(0xFF000000), blurRadius: 6)],
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(number, const ui.Offset(0, 4));

    final label = _paragraph(
      _labelFor(key.kind),
      color: const ui.Color(0xD9EAF6FF),
      fontSize: 34,
      fontWeight: ui.FontWeight.w700,
      letterSpacing: 4,
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(label, ui.Offset(0, _bakeH - label.height - 14));

    final picture = recorder.endRecording();
    final image = await picture.toImage(_bakeW.toInt(), _bakeH.toInt());
    picture.dispose();
    return image;
  }

  /// 单段居中文本（数字与中文标签共用，字号/颜色/阴影由参数区分）。
  static ui.Paragraph _paragraph(
    String text, {
    required ui.Color color,
    required double fontSize,
    required ui.FontWeight fontWeight,
    double letterSpacing = 0,
    List<ui.Shadow> shadows = const [],
  }) {
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center))
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: fontWeight,
              letterSpacing: letterSpacing,
              shadows: shadows,
            ),
          )
          ..addText(text);
    return builder.build();
  }

  /// 带符号的数值文案：+800 / -1500 / 0（set 为 0 差值时不能写成 -0）。
  static String _signedText(_PlateKey key) {
    if (key.amount == 0) return '0';
    return '${key.heal ? '+' : '-'}${key.amount}';
  }

  static String _labelFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage => '伤害',
    LpChangeKind.recover => '回复',
    LpChangeKind.pay => '支付',
    LpChangeKind.set => '变更',
  };

  /// 类型色：伤害/支付红、回复绿、直接改值青。
  static ui.Color _accentFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage || LpChangeKind.pay => CyberPalette.danger,
    LpChangeKind.recover => CyberPalette.heal,
    LpChangeKind.set => CyberPalette.cyan,
  };
}

/// 单侧牌面的运行时状态（只给本文件用）。
class _LpPlate {
  _LpPlate({required this.player, required this.mesh, required this.material});

  final int player;
  final MeshComponent mesh;
  final UnlitMaterial material;

  /// 当前要显示的贴图键（烘焙中时也已经指向目标键）。
  _PlateKey? key;

  /// 贴图是否已挂上：没挂上时牌面保持全透明，避免先闪一帧白块。
  bool textureReady = false;

  /// 是否可见：update 里据此避免每帧重复写材质/缩放。
  bool visible = false;
}
