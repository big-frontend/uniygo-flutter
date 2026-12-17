import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/resources.dart';

import '../../models/field_layout.dart';

/// 相机调试组件：**姿态罗盘 + 环视控制**合在一起。
///
/// 两者本来就是一回事的两面：一个显示相机朝向，一个改相机朝向，共用同一
/// 套相机基（right / up / back）与同一个 pivot，拆成两个类只会让调用方
/// 同时持有两个对象、两份相机状态。
///
/// ## 罗盘（显示）
/// 画面左上角画**世界 XYZ 轴**（红 +X / 绿 +Y / 蓝 +Z），位置每帧摆在
/// 「相机前方 [gizmoDistance] 处的画面角上」。
///
/// 注意不能把三根轴对齐到相机自身——那样它们永远呈现「红朝右、绿朝上、
/// 蓝朝你」，相机怎么转读数都不变（恒等式，看着就是"轴不动"）。画世界
/// 固定轴才有可能读出相机姿态：俯视时绿轴缩短、偏航时红蓝轴摆向左右。
///
/// ## 环视（控制）
/// 绕 [pivot] 用球坐标改相机朝向：
/// - [orbit] 拖拽改 yaw/pitch；
/// - [zoomBy] 滚轮改半径；
/// - [yawBy] / [pitchBy] 按钮式定角旋转；
/// - 相机被运镜改过之后调用 [markUnsynced]，下一次操作重新反解。
///
/// 只在 CameraRig 空闲时生效：分镜飞行时 rig 会覆盖相机，落地后从这里
/// 继续反解。
class CameraDebugControl extends Component3D {
  CameraDebugControl({
    required this.camera,
    this.showAxes = true,
    this.gizmoDistance = 1.8,
    this.length = 0.34,
    this.screenAnchor = const ui.Offset(-0.72, 0.62),
    Vector3? pivot,
  }) : pivot = pivot?.clone() ?? Field3DLayout.defaultCameraTarget.clone();

  final CameraComponent3D camera;

  /// 是否画罗盘（正式对局关掉，只保留环视能力）。
  final bool showAxes;

  /// 罗盘到相机的距离（世界单位）。比 HUD 平面（2.2）近，画在最上层。
  final double gizmoDistance;

  /// 单根轴的长度（世界单位）。
  final double length;

  /// 画面锚点（−1..1，−1 是左/下）——默认左上角。
  final ui.Offset screenAnchor;

  // ─────────────────────── 环视 ───────────────────────

  /// 环视中心（默认是场地中心上方的相机注视点）。
  final Vector3 pivot;

  double minRadius = 2.4;
  double maxRadius = 12;
  double minPitch = -1.30;
  double maxPitch = 1.45;

  /// 拖拽灵敏度（弧度 / 逻辑像素）。
  double dragSpeed = 0.006;

  /// 滚轮灵敏度（相对距离 / 滚轮像素）。
  double zoomSpeed = 0.0025;

  double _radius = 0;
  double _yaw = 0;
  double _pitch = 0;
  bool _synced = false;

  double get radius => _radius;
  double get yaw => _yaw;
  double get pitch => _pitch;

  /// 相机被外部改过之后，让下一次操作重新反解球坐标。
  void markUnsynced() => _synced = false;

  void _syncFromCamera() {
    final offset = camera.position - pivot;
    _radius = offset.length;
    if (_radius < 1e-4) {
      _radius = 6;
      _yaw = 0;
      _pitch = math.pi / 4;
    } else {
      _yaw = math.atan2(offset.x, offset.z);
      _pitch = math.asin((offset.y / _radius).clamp(-1.0, 1.0));
    }
    _synced = true;
  }

  /// 拖拽环视：dx/dy 是逻辑像素位移。
  void orbit(double dx, double dy) {
    if (!_synced) _syncFromCamera();
    _yaw -= dx * dragSpeed;
    _pitch = (_pitch - dy * dragSpeed).clamp(minPitch, maxPitch);
    _apply();
  }

  /// 滚轮缩放：正数拉远、负数拉近。
  void zoomBy(double delta) {
    if (!_synced) _syncFromCamera();
    _radius = (_radius * (1 + delta * zoomSpeed)).clamp(minRadius, maxRadius);
    _apply();
  }

  /// 水平旋转（按钮用，弧度）。
  void yawBy(double delta) {
    if (!_synced) _syncFromCamera();
    _yaw += delta;
    _apply();
  }

  /// 俯仰（按钮用，弧度）。
  void pitchBy(double delta) {
    if (!_synced) _syncFromCamera();
    _pitch = (_pitch + delta).clamp(minPitch, maxPitch);
    _apply();
  }

  void _apply() {
    final cp = math.cos(_pitch);
    final sp = math.sin(_pitch);
    camera.position.setValues(
      pivot.x + _radius * cp * math.sin(_yaw),
      pivot.y + _radius * sp,
      pivot.z + _radius * cp * math.cos(_yaw),
    );
    camera.target.setFrom(pivot);
  }

  // ─────────────────────── 罗盘 ───────────────────────

  final _AxisArrow _x = _AxisArrow(
    color: const ui.Color(0xFFFF4B6E),
    length: 0.34,
  );
  final _AxisArrow _y = _AxisArrow(
    color: const ui.Color(0xFF49E36B),
    length: 0.34,
  );
  final _AxisArrow _z = _AxisArrow(
    color: const ui.Color(0xFF4BA8FF),
    length: 0.34,
  );

  @override
  Future<void> onLoad() async {
    if (!showAxes) return;
    // 世界轴固定：箭头网格沿局部 +X，各自定一次旋转即可。
    _x.rotation = _alignX(Vector3(1, 0, 0));
    _y.rotation = _alignX(Vector3(0, 1, 0));
    _z.rotation = _alignX(Vector3(0, 0, 1));
    await addAll([_x, _y, _z]);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!showAxes) return;
    final pos = camera.position;
    final forward = camera.target - pos;
    if (forward.length2 < 1e-9) return;
    forward.normalize();

    var right = forward.cross(Vector3(0, 1, 0));
    if (right.length2 < 1e-9) {
      right = Vector3(1, 0, 0);
    } else {
      right.normalize();
    }
    final up = right.cross(forward)..normalize();

    final halfH = math.tan(camera.fovY * math.pi / 360) * gizmoDistance;
    final vp = camera.viewport.virtualSize;
    final aspect = vp.y > 0 ? vp.x / vp.y : 16 / 9;
    final halfW = halfH * aspect;
    position =
        pos +
        forward * gizmoDistance +
        right * (halfW * screenAnchor.dx) +
        up * (halfH * screenAnchor.dy);
  }

  static NotifyingQuaternion _alignX(Vector3 dir) {
    final from = Vector3(1, 0, 0);
    final dot = from.dot(dir).clamp(-1.0, 1.0);
    if (dot > 0.999999) {
      return NotifyingQuaternion(0, 0, 0, 1);
    }
    if (dot < -0.999999) {
      return NotifyingQuaternion(0, 0, 1, 0);
    }
    final axis = from.cross(dir)..normalize();
    return NotifyingQuaternion.axisAngle(axis, math.acos(dot));
  }
}

/// 单根轴：细杆（CuboidMesh）+ 圆锥头（ConeMesh），整体沿局部 +X。
class _AxisArrow extends Component3D {
  _AxisArrow({required ui.Color color, required double length})
    : _color = color,
      _length = length;

  final ui.Color _color;
  final double _length;

  @override
  Future<void> onLoad() async {
    final material = UnlitMaterial(albedoColor: _color);
    final thickness = _length * 0.055;
    final shaftLen = _length * 0.72;
    final headLen = _length * 0.28;
    final headRadius = _length * 0.13;

    await add(
      MeshComponent(
        mesh: CuboidMesh(
          size: Vector3(shaftLen, thickness, thickness),
          material: material,
        ),
        position: Vector3(shaftLen / 2, 0, 0),
      ),
    );
    await add(
      MeshComponent(
        mesh: ConeMesh(
          radius: headRadius,
          height: headLen,
          material: material,
          segments: 16,
        ),
        rotation: NotifyingQuaternion.euler(0, 0, -math.pi / 2),
        position: Vector3(shaftLen, 0, 0),
      ),
    );
  }
}
