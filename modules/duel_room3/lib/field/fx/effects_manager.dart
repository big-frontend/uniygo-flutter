import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/duel_effect_state.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../models/field_layout.dart';

import '../util/card_texture_cache.dart';
import '../util/tween_3d.dart';
import 'digit_atlas.dart';
import 'lp/lp_toast_layer.dart';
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
  LpToastLayer? _lpToast;
  final List<LpChangeEvent> _pendingLpChanges = [];

  /// 两块 LP 牌面的锚点。正式对局在玩家名牌建好后调用一次。
  void setupLpToast({
    required Vector3 selfAnchor,
    required Vector3 oppAnchor,
    int selfPlayer = 0,
  }) {
    if (_lpToast != null) return;
    final layer = LpToastLayer(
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

  /// 卡组洗牌：**上下交换卡片**（riffle，设计稿 `03 动效时间轴` 第 09 行「切洗」）。
  ///
  /// 不再是横向抖动：把牌堆当成两摞卡——一摞抬起、两摞交错落下，读起来
  /// 就是「顺序被打乱」。实现上生成 [_riffleCards] 张临时卡背，分成上下
  /// 两摞：0~0.4 各自分开并抬升，0.4~1 交叉换到对面并落下，尾段淡出。
  static const int _riffleCards = 6;
  static const double _riffleDuration = 0.55;

  Future<void> playDeckShuffle(Vector3 at) async {
    final back = await CardTextureCache.instance.cardBack();
    final mats = <UnlitMaterial>[];
    final plates = <MeshComponent>[];
    final starts = <Vector3>[];
    for (var i = 0; i < _riffleCards; i++) {
      final mat = UnlitMaterial(albedoTexture: back);
      mats.add(mat);
      // 一摞牌：每张沿 +Y 错开 6mm，避免同面 z-fighting。
      final base = at + Vector3(0, 0.045 + 0.006 * i, 0);
      final plate = MeshComponent(
        mesh: PlaneMesh(size: Vector2(0.62, 0.90), material: mat),
        position: base,
      );
      // ttl 比动画略长：最后一帧交给淡出。
      _spawnTransient(plate, ttl: _riffleDuration + 0.08);
      plates.add(plate);
      starts.add(base);
    }
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: _riffleDuration,
        apply: (t) {
          // 前半段分开成两摞，后半段交叉落下（上下互换）。
          final split = (t / 0.4).clamp(0.0, 1.0);
          final cross = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
          for (var i = 0; i < plates.length; i++) {
            final plate = plates[i];
            // 偶数张算「上摞」，先向上分开；随后交叉到下方。
            final dir = i.isEven ? -1.0 : 1.0;
            final dz = dir * 0.12 * split - dir * 0.26 * cross;
            // 两次抬升：分开时轻抬，交叉时高抬（像把牌抽出来）。
            final lift =
                math.sin(split * math.pi) * 0.035 +
                math.sin(cross * math.pi) * 0.10 * (i.isEven ? 1.0 : 0.75);
            plate.position.setFrom(starts[i] + Vector3(0, lift, dz));
            // 交叉时绕 Y 轻摆，避免两张卡完全重合像穿模。
            plate.rotation.setFrom(
              Quaternion.euler(0, dir * 0.16 * math.sin(t * math.pi), 0),
            );
          }
          // 尾段淡出：读作「洗好的牌收回牌堆」。
          if (t > 0.78) {
            final a = 1 - (t - 0.78) / 0.22;
            for (final mat in mats) {
              mat.albedoColor = const ui.Color(0xFFFFFFFF).withValues(alpha: a);
            }
          }
        },
      ),
    );
    // 洗牌起手的粒子：与卡堆抬升同一刻。
    particles.burst(
      origin: at + Vector3(0, 0.16, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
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
    void Function()? onArrived,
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
      onArrived: onArrived,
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

