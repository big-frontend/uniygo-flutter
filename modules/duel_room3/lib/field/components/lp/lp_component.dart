import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import '../../../theme/cyber_skin.dart';
import '../../util/tween_3d.dart';
import '../../vfx/digit_atlas.dart';
import '../../vfx/vfx_runtime.dart';
import 'lp_plate.dart';
import 'lp_toast_baker.dart';
import 'lp_toast_entry.dart';
import 'plate_key.dart';

export 'lp_plate.dart';
export 'lp_toast_entry.dart';
export 'plate_key.dart';

/// 单侧 LP 组件：一个实例只负责一侧牌面的 LP toast/动效与锚点，
/// 不持有/操作其他业务组件（名牌闪烁、震屏由调用方自行处理）。
///
/// 场景装配 `selfLpComponent` 与 `oppoLpComponent` 两个实例，
/// 各自绑定一个锚点；与 `duelLpProvider` 对应的表现事件按侧分发后，
/// 外部只需调用 Android Toast 风格的 [show]（可传 [anchor] 覆盖落点）。

class LpComponent extends Component3D {
  LpComponent({required this.runtime, required Vector3 anchor})
    : _anchor = anchor.clone();

  final VfxRuntime runtime;

  /// 本侧默认锚点（世界坐标）；[show] 的 anchor 可逐条覆盖。
  Vector3 _anchor;

  /// 更新本侧默认锚点。
  void setAnchor(Vector3 anchor) => _anchor = anchor.clone();

  TweenEngine3D get tweens => runtime.tweens;

  void _spawnTransient(
    Component3D component, {
    required double ttl,
    void Function()? onDone,
  }) => runtime.spawnTransient(component, ttl: ttl, onDone: onDone);

  /// 牌面世界尺寸。10:3 与烘焙画布 640×192 同比，字形不会被拉伸。
  static const double plateWidth = 1.2;
  static const double plateHeight = 0.36;

  /// 单条 toast 的总存活时长（与动画同源）。
  static const int lifetimeMs = 1400;
  static const Duration lifetime = Duration(milliseconds: lifetimeMs);
  static const double lifetimeSeconds = lifetimeMs / 1000;

  /// 同 kind 合并窗口（800ms 内连续伤害累加为一个数字）。
  static const Duration _mergeWindow = Duration(milliseconds: 800);

  /// 总时长：与 [lifetimeSeconds] 同源。
  static const double totalDuration = lifetimeSeconds;

  /// 弹入时长（room1 的 150ms）。
  static const double scaleInDuration = 0.15;

  /// 末段上飘淡出时长（room1 的 350ms）。
  static const double fadeOutDuration = 0.35;

  /// 淡出期间上飘的世界距离（约牌面高度的 45%，读起来是"往上飘走"）。
  static const double riseHeight = 0.16;

  /// 缩放到 0 会退化矩阵；留一个极小值，视觉上等同不可见。
  static const double _minScale = 0.01;

  LpToastEntry? _entry;
  LpPlate? _plateRuntime;
  final TweenEngine3D _toastTweens = TweenEngine3D();
  int _animToken = 0;

  final LpToastBaker _toastBaker = LpToastBaker();

  bool _built = false;

  final List<MeshComponent> _digitPool = [];

  /// 显示本侧一条 LP toast（Android Toast 风格接口）。
  ///
  /// [anchor] 为可选的世界坐标锚点：传了就用它定位本次 toast，
  /// 不传则使用组件默认锚点（selfAnchor/oppAnchor 拆成两个实例后各自持有）。
  ///
  /// 同 kind 800ms 内的连续事件合并成一个累加值并重置动画。
  void show(LpChangeEvent event, {Vector3? anchor}) {
    final previous = _entry;
    final LpToastEntry entry;
    if (previous != null &&
        previous.kind == event.kind &&
        previous.age <= _mergeWindow) {
      previous
        ..delta += event.delta
        ..age = Duration.zero
        ..anchor = anchor;
      entry = previous;
    } else {
      entry = LpToastEntry(
        player: event.player,
        delta: event.delta,
        kind: event.kind,
        anchor: anchor,
      );
      _entry = entry;
    }
    if (!_built) return;
    _startAnimation(entry);
  }

  @override
  Future<void> onLoad() async {
    _build();
    final entry = _entry;
    if (entry != null) _startAnimation(entry);
  }

  void _build() {
    final material = UnlitMaterial(albedoColor: const ui.Color(0x00FFFFFF));
    final mesh = MeshComponent(
      mesh: PlaneMesh(
        size: Vector2(plateWidth, plateHeight),
        material: material,
      ),
      position: _anchor,
      scale: Vector3.all(_minScale),
    );
    add(mesh);
    _plateRuntime = LpPlate(mesh: mesh, material: material);
    _built = true;
  }

  Vector3 _anchorFor(LpToastEntry entry) => entry.anchor ?? _anchor;

  void _startAnimation(LpToastEntry entry) {
    final plate = _plateRuntime;
    if (plate == null) return;
    _animToken += 1;
    final token = _animToken;
    final anchor = _anchorFor(entry);
    _toastBaker.bind(plate, _keyFor(entry));
    _faceCamera(plate);
    _applyVisual(plate, 0, anchor);
    _toastTweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: totalDuration,
        ease: easeLinear,
        apply: (t) {
          if (_animToken != token) return;
          _applyVisual(plate, t, anchor);
        },
        onComplete: () {
          if (_animToken != token) return;
          _hide(plate);
        },
      ),
    );
  }

  /// t ∈ [0,1] 映射到缩放、上飘、透明度，并落到指定世界锚点。
  void _applyVisual(LpPlate plate, double t, Vector3 anchor) {
    final elapsed = t * totalDuration;
    final pop = (elapsed / scaleInDuration).clamp(0.0, 1.0);
    final scale = _minScale + (1 - _minScale) * easeOutBack(pop);
    final fade =
        ((elapsed - (totalDuration - fadeOutDuration)) / fadeOutDuration).clamp(
          0.0,
          1.0,
        );
    plate.visible = true;
    plate.mesh.scale.setFrom(Vector3.all(scale));
    plate.mesh.position.setFrom(
      Vector3(anchor.x, anchor.y + fade * riseHeight, anchor.z),
    );
    final alpha = plate.textureReady ? 1 - fade : 0.0;
    plate.material.albedoColor = const ui.Color(
      0xFFFFFFFF,
    ).withValues(alpha: alpha.clamp(0.0, 1.0));
  }

  void _hide(LpPlate plate) {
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
  void _faceCamera(LpPlate plate) {
    // 用**相机基**而不是「牌面到相机的连线」做 billboard。
    //
    // 后者对偏轴的牌面会让 right/down 带上水平分量，俯视时文字会被卷成
    // 斜条；这里直接取相机 forward/right/screen-up，所有牌面严格与屏幕
    // 平行，长边必然水平。
    final forward = runtime.camera.forward;
    if (forward.length2 < 1e-8) return;
    forward.normalize();
    final right = runtime.camera.right;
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
    // 先推进条目 age：到期后本帧就把牌面收掉，避免多留一帧透明牌。
    final entry = _entry;
    if (entry != null && dt > 0) {
      entry.age += Duration(
        microseconds: (dt * Duration.microsecondsPerSecond).round(),
      );
      if (entry.age >= lifetime) _entry = null;
    }
    _toastTweens.tick(dt);
    final camPos = runtime.camera.position;
    final plate = _plateRuntime;
    if (_built && plate != null) {
      if (_entry != null) {
        _faceCamera(plate);
      } else {
        _hide(plate);
      }
    }
    // 伤害/回复数字 billboard：面向相机。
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

  @override
  void onRemove() {
    _toastTweens.clear();
    _entry = null;
    super.onRemove();
  }

  PlateKey _keyFor(LpToastEntry entry) => (
    amount: entry.delta.abs(),
    kind: entry.kind,
    // delta==0 时符号位没有意义（_signedText 会直接画 "0"）。
    heal: entry.delta > 0,
  );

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
}
