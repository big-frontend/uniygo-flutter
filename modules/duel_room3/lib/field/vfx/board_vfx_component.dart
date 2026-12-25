import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_board_state.dart';
import 'package:duelink/duelink.dart' show POS_DEFENSE;
import 'package:flutter/foundation.dart' show visibleForTesting;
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

// ── 战斗演出信息牌：牌面布局（贴图像素坐标系，原点左上）───────────────
//
// 所有尺寸都从这几个常量推出来：改一处，牌高、文字带、格子宽全部跟着走，
// 不会出现「贴图变高了但文字还按老位置画」的半截错位。
const int _texWidth = 512;

/// 牌的世界宽度（略宽于一张卡 0.66：名字 + 两个数值格要横得下）。
const double _worldW = 1.10;

/// 贴图像素 → 世界单位。世界高度一律由像素高度反算，
/// 这样直接攻击多出来的那条 DIRECT 条带也按同一比例缩放，不会变形。
const double _pxPerUnit = _texWidth / _worldW;

const double _padX = 26;
const double _padTop = 18;
const double _padBottom = 20;

/// 名字带高度（段落实际高度由字体度量决定，这里给的是**带**高）。
const double _nameBandH = 64;
const double _nameSepGap = 10;
const double _sepThickness = 2;
const double _statsGap = 14;
const double _statCellH = 104;
const double _directGap = 14;
const double _directH = 44;

/// 普通战斗牌高（名字 + ATK/DEF）。
const double _normalHeightPx =
    _padTop +
    _nameBandH +
    _nameSepGap +
    _sepThickness +
    _statsGap +
    _statCellH +
    _padBottom;

/// 直接攻击牌高（多一条 DIRECT 徽标带）。
const double _directHeightPx = _normalHeightPx + _directGap + _directH;

/// 弹出起始缩放：0 → 会给 [Quaternion] / 法线算出零长，用极小的正数。
const double _popStart = 0.01;

/// 底板填充：近黑深蓝，与 HUD 面板 / 连锁徽标同一色系。
const ui.Color _plateFill = ui.Color(0xE60A1421);

/// 高亮格里的字色（深色压在亮色底上，透视缩小后仍然读得清）。
const ui.Color _highlightInk = ui.Color(0xFF061018);

/// 战斗演出信息牌当前所处的时间轴阶段。
///
/// 渲染不依赖它，纯粹给单测 / 调试一个可断言的中间态：
/// 什么时候还在弹入、什么时候进停留、什么时候开始淡出。
enum BattlePanelPhase { idle, popIn, hold, fadeOut }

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

/// 与 `duelBoardProvider` 对应的场地/卡牌动效组件：
/// 召唤门、攻击光束/命中、送墓落地、卡组顶脉冲、抽牌/移牌飞行。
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

  // ───────────────────────── 离场落点 ─────────────────────────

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
    _updateBattlePanels(dt);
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

  /// 弹入时长：起手要快，不能让信息和光束抢同一拍。
  static const double popDuration = 0.18;

  /// 停留时长：够读完名字 + 两个数值（约 0.9s），又不会拖住下一次宣言。
  static const double holdDuration = 0.9;

  /// 淡出时长：比弹入慢一档，收得柔和一些。
  static const double fadeDuration = 0.3;

  /// 信息牌离锚点（卡位中心）的高度。
  ///
  /// 卡是平铺在格子上的一张薄卡（卡心离地仅 0.03），0.7 的高度让牌面
  /// 悬在卡上方、既不压住卡图，也不至于飘到对方半场。
  static const double anchorLift = 0.7;

  /// billboard 的 roll 常量（平面默认躺在 XZ 平面，立起来正好 90°）。
  static const double _halfPi = 1.5707963;

  final TweenEngine3D _panelTweens = TweenEngine3D();

  /// 当前挂在身上的牌（最多两块：攻方 + 守方）。
  final List<_PanelNode> _panels = [];

  BattlePanelPhase _phase = BattlePanelPhase.idle;
  bool _showing = false;

  /// 动画令牌：每次 show / 摘牌自增，旧补间与旧烘焙结果立刻失效
  /// （[TweenEngine3D] 只支持整体 clear，没有单条取消）。
  int _panelToken = 0;

  Future<void>? _pendingBake;

  /// 是否正在演出（从 show 到淡出结束都算 true）。
  bool get isShowing => _showing;

  /// 当前时间轴阶段。
  BattlePanelPhase get phase => _phase;

  /// 当前画面上的牌数：0 = 还没烘好 / 已收场，1 = 直接攻击，2 = 普通战斗。
  int get panelCount => _panels.length;

  /// 贴图烘焙（[ui.Picture.toImage]）与挂牌的 Future。
  ///
  /// 生产代码不需要等它；单测要断言「牌真的挂上去了」时 `await` 一下，
  /// 免得和离屏渲染的异步时序打架。
  @visibleForTesting
  Future<void>? get pendingBake => _pendingBake;

  /// 弹出一次战斗信息。
  ///
  /// - [attackerAnchor] / [defenderAnchor] 是**卡位中心**的世界坐标，
  ///   抬升量由组件自己加（见 [anchorLift]）；
  /// - 直接攻击（[BattlePresentation.isDirectAttack]）只画攻方一块，
  ///   并在牌上写 DIRECT；此时即使传了 [defenderAnchor] 也不会画第二块；
  /// - 重复调用会先摘掉上一批牌、作废旧烘焙，不会两块叠在一起。
  void showBattlePanel(
    BattlePresentation presentation, {
    required Vector3 attackerAnchor,
    Vector3? defenderAnchor,
  }) {
    final token = ++_panelToken;
    _panelTweens.clear();
    _clearPanels();
    _phase = BattlePanelPhase.popIn;
    _showing = true;

    // 直接攻击没有守方数值可写：以 isDirectAttack 为准，不信锚点。
    final defender = presentation.isDirectAttack ? null : defenderAnchor;
    final bake = _buildPanels(
      presentation,
      attackerAnchor: attackerAnchor,
      defenderAnchor: defender,
      token: token,
    );
    _pendingBake = bake;
    // 烘焙失败（极少数无 GPU / 离屏环境 toImage 会抛）时不留下永久隐形的
    // 组件：复位成 idle，等下一次 show 重来。
    unawaited(
      bake.catchError((Object _) {
        if (token != _panelToken) return;
        _phase = BattlePanelPhase.idle;
        _showing = false;
        _clearPanels();
      }),
    );
  }

  /// 烘焙贴图 → 挂牌 → 起播。
  Future<void> _buildPanels(
    BattlePresentation presentation, {
    required Vector3 attackerAnchor,
    required Vector3? defenderAnchor,
    required int token,
  }) async {
    final specs = <_PanelSpec>[
      _PanelSpec(
        name: presentation.attackerName,
        attack: presentation.attackerAttack,
        defense: presentation.attackerDefense,
        defensePosition: _isDefense(presentation.attackerPosition),
        anchor: attackerAnchor + Vector3(0, anchorLift, 0),
        accent: _attackerAccent,
        direct: presentation.isDirectAttack,
      ),
      if (defenderAnchor != null)
        _PanelSpec(
          name: presentation.defenderName ?? '',
          attack: presentation.defenderAttack,
          defense: presentation.defenderDefense,
          defensePosition: _isDefense(presentation.defenderPosition),
          anchor: defenderAnchor + Vector3(0, anchorLift, 0),
          accent: _defenderAccent,
          direct: false,
        ),
    ];

    // 两块牌并行烘焙：toImage 是异步的，串行会让第二块白等一帧。
    final images = await Future.wait([
      for (final spec in specs) _paintPanel(spec),
    ]);
    if (token != _panelToken) {
      // 烘焙期间又 show 了一次：这批图作废，别让旧牌盖住新牌。
      // 这里只有「废弃」分支需要主动 dispose——正常路径的图交给
      // ImageTexture 转成字节后由 GC 回收（与 DigitAtlas 的惯例一致）。
      for (final image in images) {
        image.dispose();
      }
      return;
    }

    final textures = await Future.wait([
      for (final image in images) ImageTexture.create(image),
    ]);
    if (token != _panelToken) return;

    for (var i = 0; i < specs.length; i++) {
      final spec = specs[i];
      final material = UnlitMaterial(albedoTexture: textures[i]);
      final plate = MeshComponent(
        mesh: PlaneMesh(
          // 高度按贴图像素反算：DIRECT 牌更高，宽高比始终等于贴图比例。
          size: Vector2(_worldW, spec.heightPx / _pxPerUnit),
          material: material,
        ),
      );
      final node = _PanelNode(
        anchor: spec.anchor,
        material: material,
        plate: plate,
      );
      _panels.add(node);
      add(node);
    }

    // 弹入：scale 0.01 → 1，easeOutBack（与连锁徽标 / 伤害数字同一缓动）。
    for (final panel in _panels) {
      _panelTweens.addScalar(
        ScalarTween(
          from: _popStart,
          to: 1.0,
          duration: popDuration,
          ease: easeOutBack,
          apply: (v) {
            if (token != _panelToken) return;
            panel.scale.setFrom(Vector3.all(v));
          },
        ),
      );
    }
    _afterPanel(popDuration, () {
      if (token != _panelToken) return;
      _phase = BattlePanelPhase.hold;
    });
    _afterPanel(popDuration + holdDuration, () {
      if (token != _panelToken) return;
      _startFadeOut(token);
    });
  }

  /// 淡出并摘牌。
  void _startFadeOut(int token) {
    _phase = BattlePanelPhase.fadeOut;
    for (final panel in _panels) {
      // 只动 alpha：牌面是程序化贴图（自带 alpha 通道），把 albedoColor
      // 的 alpha 从 1 拉到 0 就是整块渐隐；底板和文字一起淡，不会出现
      // 「字没了板还在」的两段。
      final base = panel.material.albedoColor;
      _panelTweens.addScalar(
        ScalarTween(
          from: 1.0,
          to: 0.0,
          duration: fadeDuration,
          ease: easeInCubic,
          apply: (alpha) {
            if (token != _panelToken) return;
            panel.material.albedoColor = base.withValues(alpha: alpha);
          },
        ),
      );
    }
    // 收尾统一挂一条延时补间：写在每块牌的 onComplete 上会被摘两次。
    _afterPanel(fadeDuration, () {
      if (token != _panelToken) return;
      _phase = BattlePanelPhase.idle;
      _showing = false;
      _clearPanels();
    });
  }

  /// 延迟 [delay] 秒后执行 [fn]（借道补间引擎的空标量补间）。
  void _afterPanel(double delay, void Function() fn) {
    _panelTweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: delay,
        apply: (_) {},
        onComplete: fn,
      ),
    );
  }

  void _clearPanels() {
    for (final panel in _panels) {
      panel.removeFromParent();
    }
    _panels.clear();
  }

  @override
  void onRemove() {
    _panelTweens.clear();
    _panels.clear();
    _showing = false;
    _phase = BattlePanelPhase.idle;
    super.onRemove();
  }

  /// 推进战斗信息牌时间轴并让每块牌各自朝相机（billboard）。
  void _updateBattlePanels(double dt) {
    _panelTweens.tick(dt);
    final camPos = VfxRuntime.instance.camera.position;
    // billboard：**每块牌各自**转向相机。两块牌在同一世界的不同位置，
    // 与相机的连线方向不同，共用一个朝向会让其中一块明显侧倾。
    for (final panel in _panels) {
      final toCam = camPos - panel.position;
      final dist = toCam.length;
      // 相机贴在牌上时 atan2(0,0) 没有意义——保持上一帧朝向即可。
      if (dist <= 1e-4) continue;
      final yaw = math.atan2(toCam.x, toCam.z);
      final pitch = -math.asin((toCam.y / dist).clamp(-1.0, 1.0));
      panel.rotation.setFrom(Quaternion.euler(yaw, _halfPi + pitch, 0));
    }
  }

  // ───────────────────────── 贴图烘焙 ─────────────────────────

  /// 攻方强调色：赛博皮肤亮青，经典皮肤回落青。
  static ui.Color get _attackerAccent =>
      CyberSkin.isOn ? CyberPalette.cyan : CyberPalette.classicCyan;

  /// 守方强调色：赛博皮肤品红，经典皮肤回落红（对应场地「对方」色）。
  static ui.Color get _defenderAccent =>
      CyberSkin.isOn ? CyberPalette.magenta : CyberPalette.classicDanger;

  /// 是否守备表示。
  ///
  /// 只能用表示形式位判断：[POS_DEFENSE] 同时盖住表侧守备
  /// （`POS_FACEUP_DEFENSE`）与里侧守备（`POS_FACEDOWN_DEFENSE`）。
  /// 不能看卡牌 yaw：对方侧还要叠加 180° 朝向翻转（见
  /// `Field3DLayout.orientedCardYaw`），攻击表示的对方卡 yaw 也是 π。
  static bool _isDefense(int? position) =>
      position != null && position & POS_DEFENSE != 0;

  /// 数值缺省（biz 侧可能没给）时画问号，不要假装是 0。
  static String _statText(int? value) => value == null ? '?' : '$value';

  /// 烘焙一块牌（Canvas 程序化贴图）。
  ///
  /// 顺序即阅读顺序：侧别色顶条 → 名字 → 分隔线 → ATK/DEF 两格 →
  /// （直接攻击时）DIRECT 徽标。
  Future<ui.Image> _paintPanel(_PanelSpec spec) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final h = spec.heightPx;

    // 底板 + 侧别色描边（编程式贴图没有阴影，靠描边读出牌的轮廓）
    final plate = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, _texWidth.toDouble(), h),
      const ui.Radius.circular(22),
    );
    canvas.drawRRect(plate, ui.Paint()..color = _plateFill);
    canvas.drawRRect(
      plate.deflate(2),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = spec.accent,
    );

    // 顶部侧别色条：不看名字也能一眼分出攻守
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(_padX, _padTop, _texWidth - _padX * 2, 4),
        const ui.Radius.circular(2),
      ),
      ui.Paint()..color = spec.accent.withValues(alpha: 0.55),
    );

    // 名字（唯一可能出现中文的一行，必须走 ParagraphBuilder）
    _drawText(
      canvas,
      text: spec.name,
      left: _padX,
      top: _padTop + 8,
      width: _texWidth - _padX * 2,
      height: _nameBandH,
      style: ui.TextStyle(
        color: CyberPalette.textPrimary,
        fontSize: 50,
        fontWeight: ui.FontWeight.w700,
        letterSpacing: 1,
        shadows: [
          ui.Shadow(color: spec.accent.withValues(alpha: 0.55), blurRadius: 12),
        ],
      ),
      ellipsis: '…',
    );

    // 分隔线
    final sepY = _padTop + _nameBandH + _nameSepGap;
    canvas.drawLine(
      ui.Offset(_padX, sepY),
      ui.Offset(_texWidth - _padX, sepY),
      ui.Paint()
        ..strokeWidth = _sepThickness
        ..color = spec.accent.withValues(alpha: 0.30),
    );

    // ATK / DEF 两格：守备高亮 DEF、攻击高亮 ATK
    final statsTop = sepY + _sepThickness + _statsGap;
    final cellW = (_texWidth - _padX * 2 - _statsGap) / 2;
    _drawStatCell(
      canvas,
      left: _padX,
      top: statsTop,
      width: cellW,
      height: _statCellH,
      label: 'ATK',
      value: _statText(spec.attack),
      accent: spec.accent,
      highlighted: !spec.defensePosition,
    );
    _drawStatCell(
      canvas,
      left: _padX + cellW + _statsGap,
      top: statsTop,
      width: cellW,
      height: _statCellH,
      label: 'DEF',
      value: _statText(spec.defense),
      accent: spec.accent,
      highlighted: spec.defensePosition,
    );

    if (spec.direct) {
      // DIRECT 徽标：直接攻击时牌面上没有任何守方数值，用一条居中徽标
      // 把「这次是打脸」说清楚，免得读成守方数值缺失。
      final directTop = statsTop + _statCellH + _directGap;
      const badgeW = 220.0;
      final badgeLeft = (_texWidth - badgeW) / 2;
      final badge = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(badgeLeft, directTop, badgeW, _directH),
        const ui.Radius.circular(_directH / 2),
      );
      canvas.drawRRect(
        badge,
        ui.Paint()..color = spec.accent.withValues(alpha: 0.18),
      );
      canvas.drawRRect(
        badge.deflate(2),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = spec.accent,
      );
      _drawText(
        canvas,
        text: 'DIRECT',
        left: badgeLeft,
        top: directTop,
        width: badgeW,
        height: _directH,
        style: ui.TextStyle(
          color: spec.accent,
          fontSize: 30,
          fontWeight: ui.FontWeight.w900,
          letterSpacing: 6,
        ),
      );
    }

    // toImage 是异步的（Impeller 下 toImageSync 可能拿到空白图），
    // 与 `CardBadge` / `SlotLabelPainter` 同一管线。
    return recorder.endRecording().toImage(_texWidth, h.round());
  }

  /// 画一格 ATK / DEF。
  ///
  /// 高亮格用实心侧别色 + 深色字（整块亮起来），另一格只留暗描边 + 灰字。
  /// 这样「这次战斗生效的是哪一项」在透视缩小、牌面只有几十像素时也能读出来。
  void _drawStatCell(
    ui.Canvas canvas, {
    required double left,
    required double top,
    required double width,
    required double height,
    required String label,
    required String value,
    required ui.Color accent,
    required bool highlighted,
  }) {
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(left, top, width, height),
      const ui.Radius.circular(14),
    );
    if (highlighted) {
      canvas.drawRRect(
        rrect,
        ui.Paint()..color = accent.withValues(alpha: 0.92),
      );
      _drawText(
        canvas,
        text: label,
        left: left,
        top: top + 10,
        width: width,
        height: 30,
        style: ui.TextStyle(
          color: _highlightInk.withValues(alpha: 0.72),
          fontSize: 26,
          fontWeight: ui.FontWeight.w700,
          letterSpacing: 4,
        ),
      );
      _drawText(
        canvas,
        text: value,
        left: left,
        top: top + 40,
        width: width,
        height: 58,
        style: ui.TextStyle(
          color: _highlightInk,
          fontSize: 56,
          fontWeight: ui.FontWeight.w900,
        ),
      );
      return;
    }
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0x14FFFFFF));
    canvas.drawRRect(
      rrect.deflate(1.5),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent.withValues(alpha: 0.28),
    );
    _drawText(
      canvas,
      text: label,
      left: left,
      top: top + 10,
      width: width,
      height: 30,
      style: ui.TextStyle(
        color: CyberPalette.textSecondary,
        fontSize: 26,
        fontWeight: ui.FontWeight.w700,
        letterSpacing: 4,
      ),
    );
    _drawText(
      canvas,
      text: value,
      left: left,
      top: top + 40,
      width: width,
      height: 58,
      style: ui.TextStyle(
        color: CyberPalette.textSecondary,
        fontSize: 56,
        fontWeight: ui.FontWeight.w900,
      ),
    );
  }

  /// 在 [top] 起、高 [height] 的带内垂直居中画一行字。
  ///
  /// 段落的实际高度依赖字体度量，只有 build 之后才知道，所以统一在这里
  /// 做「带内居中」，布局常量只管带的位置，不会因为换字体而错位。
  void _drawText(
    ui.Canvas canvas, {
    required String text,
    required double left,
    required double top,
    required double width,
    required double height,
    required ui.TextStyle style,
    ui.TextAlign align = ui.TextAlign.center,
    String? ellipsis,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: align, maxLines: 1, ellipsis: ellipsis),
    )..pushStyle(style);
    builder.addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(left, top + (height - paragraph.height) / 2),
    );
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

/// 单块牌：一个 billboard 组 + 一张贴图平面。
///
/// 为什么额外套一层组：billboard 的旋转中心、弹入的缩放中心都必须是
/// **这块牌自己的中心**。若把贴图直接挂在 [BoardVfxComponent] 根上，
/// 两块牌会共享根节点（世界原点）作为缩放中心，弹出时会从原点飞过来，
/// 而不是从卡位上方长出来。
class _PanelNode extends Component3D {
  _PanelNode({
    required Vector3 anchor,
    required this.material,
    required Component3D plate,
  }) : super(
         position: anchor,
         scale: Vector3.all(_popStart),
         children: [plate],
       );

  /// 牌面材质：淡出时改它的 albedoColor alpha。
  final UnlitMaterial material;
}

/// 一块牌要画的全部内容（烘焙与布局之间唯一的契约）。
class _PanelSpec {
  const _PanelSpec({
    required this.name,
    required this.attack,
    required this.defense,
    required this.defensePosition,
    required this.anchor,
    required this.accent,
    required this.direct,
  });

  final String name;
  final int? attack;
  final int? defense;

  /// 是否守备表示（true → 高亮 DEF）。
  final bool defensePosition;

  /// 牌心世界坐标（锚点已抬升过）。
  final Vector3 anchor;

  /// 侧别强调色：攻方青、守方品红。
  final ui.Color accent;

  /// 是否直接攻击（只有攻方牌为 true，牌会多一条 DIRECT 条带）。
  final bool direct;

  /// 贴图像素高度：直接攻击多一条 DIRECT 徽标带，牌更高。
  double get heightPx => direct ? _directHeightPx : _normalHeightPx;
}
