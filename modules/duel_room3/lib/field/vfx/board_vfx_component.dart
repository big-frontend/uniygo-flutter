import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart' show ChainFailure;
import 'package:duel_room3/field/components/card/card_badge.dart';
import 'package:duel_room3/field/components/card/card_foreground.dart';
import 'package:duel_room3/field/components/card/texture_plane_component.dart';
import 'package:duel_room3/field/vfx/ring_mesh.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../models/field_layout.dart';
import 'package:biz/components/card_image3d.dart';
import '../util/tween_3d.dart';
import 'particle_system_3d.dart';
import 'vfx_runtime.dart';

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

/// 经典皮肤破坏色：战斗偏炽橙，效果偏紫（与命中/召唤色区分）。
const _classicBattleDestroyColor = ui.Color(0xFFFF6B3D);
const _classicEffectDestroyColor = ui.Color(0xFFB45AFF);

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

/// 场地动效：场地交换、召唤和抽牌、移牌飞行。
class BoardVfxComponent extends Component3D {
  BoardVfxComponent();

  TweenEngine3D get tweens => VfxRuntime.instance.tweens;
  ParticleSystem3D get particles => VfxRuntime.instance.particles;

  /// 飞行中的卡面（只用于逐帧做「卡图上边朝屏幕上方」的 yaw）。
  final List<_FlightVisual> _flightVisuals = [];

  void _spawnTransient(
    Component3D component, {
    required double ttl,
    void Function()? onDone,
  }) => VfxRuntime.instance.spawnTransient(component, ttl: ttl, onDone: onDone);

  void _after(double delay, void Function() fn) =>
      VfxRuntime.instance.after(delay, fn);

  /// 场上交换（MSG_SWAP）：场地中心闪光爆发。
  void playFieldSwap() {
    particles.burst(
      origin: Vector3(0, 0.22, 0),
      color: const ui.Color(0xFFB7E7FF),
      count: 20,
      speed: 2.4,
      life: 0.5,
    );
  }

  // ───────────────────────── 破坏 ─────────────────────────

  /// 场上卡被破坏：在 [at]（卡槽中心）爆发粒子。
  ///
  /// [battle] 为 true 表示战斗破坏（更炽热、数量更多），否则按效果破坏处理
  /// （紫调能量爆散）。两者都叠一层白色亮粒子，作为破坏瞬间的闪光碎屑。
  void playDestroyVfx(Vector3 at, {bool battle = false}) {
    final cyber = CyberSkin.isOn;
    final color = cyber
        ? (battle ? CyberPalette.impact : CyberPalette.violet)
        : (battle ? _classicBattleDestroyColor : _classicEffectDestroyColor);
    final origin = at + Vector3(0, 0.16, 0);
    particles.burst(
      origin: origin,
      color: color,
      count: battle ? (cyber ? 42 : 30) : (cyber ? 32 : 24),
      speed: battle ? (cyber ? 4.2 : 3.6) : (cyber ? 3.4 : 2.9),
      upBias: battle ? 0.85 : 1.0,
      life: battle ? 0.75 : 0.65,
      size: battle ? 0.11 : 0.10,
    );
    particles.burst(
      origin: origin,
      color: const ui.Color(0xFFFFFFFF),
      count: battle ? 12 : 8,
      speed: battle ? 3.2 : 2.6,
      upBias: 1.2,
      life: 0.38,
      size: 0.06,
      gravity: -0.6,
      drag: 2.2,
    );
  }

  // ───────────────────────── 召唤 ─────────────────────────

  /// 在 [at]（地砖中心，y=0 平面）播放召唤特效：召唤门圆环 + 光柱 + 粒子爆发。
  void playSummonVfx(Vector3 at, SummonEffectType vfx) {
    final cyber = CyberSkin.isOn;
    final color = (cyber ? _cyberSummonColors : _classicSummonColors)[vfx]!;
    if (vfx == SummonEffectType.set) {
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
    ChainFailure? chainFailure,
    int? chainSequence,
    bool destroyed = false,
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
    if (chainFailure != null || destroyed) {
      // 连锁无效或破坏离场的卡在飞行途中继续显示覆盖层（两者同时存在时
      // 只显示裂纹破坏样式，不叠加 BAN），落地销毁时一起消失。
      final ban = TexturePlaneComponent(
        size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
        position: Vector3(0, 0.008, 0),
      )..show(
        () => destroyed
            ? CardForeground.chainDestroy()
            : CardForeground.chainBan(chainFailure!),
      );
      card.add(ban);
    }
    if (chainSequence != null) {
      // 连锁序号角标跟卡一起飞，落地销毁时一起隐藏。
      final badge = CardBadge(
        size: Vector2(CardBadge.chainW, CardBadge.chainH),
        position: Vector3(
          -Field3DLayout.cardW / 2 + CardBadge.chainW / 2 + 0.02,
          CardBadge.statusY,
          -Field3DLayout.cardH / 2 + CardBadge.chainH / 2 + 0.02,
        ),
      )..show(
        () => CardBadge.chain(chainSequence, negated: chainFailure != null),
      );
      card.add(badge);
    }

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
    void apply(ImageTexture texture, {bool isFinal = true}) {
      if (visual.done) return;
      if (!isFinal && visual.textured) return;
      if (isFinal) visual.textured = true;
      visual.material
        ..albedoColor = const ui.Color(0xFFFFFFFF)
        ..albedoTexture = texture;
    }

    if (!faceDown && code > 0) {
      CardTextureCache.instance
          .placeholderTexture(code)
          .then((texture) => apply(texture, isFinal: false));
      CardTextureCache.instance.ensure(code, (texture) => apply(texture));
      // 可见卡优先异步加载卡面：加载中显示 code 占位图，不用卡背兜底。
      return;
    }
    AstralSleeve.texture().then((texture) => apply(texture));
  }

  @override
  void update(double dt) {
    final camPos = VfxRuntime.instance.camera.position;
    for (final visual in _flightVisuals) {
      if (visual.done || !visual.faceCamera) continue;
      final p = visual.card.position;
      final dx = camPos.x - p.x;
      final dz = camPos.z - p.z;
      if (dx.abs() < 1e-5 && dz.abs() < 1e-5) continue;
      visual.card.rotation.setFrom(Quaternion.euler(math.atan2(dx, dz), 0, 0));
    }
  }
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
