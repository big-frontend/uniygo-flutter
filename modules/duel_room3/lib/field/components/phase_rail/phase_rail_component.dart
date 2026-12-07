import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:vector_math/vector_math.dart';

import '../../util/raycast_3d.dart';

import 'package:duelink/duelink.dart' show DuelPhase;
import 'phase_rail_geometry.dart';
import '../ground_panel_component.dart';
import 'phase_rail_painter.dart';

/// 右侧竖排阶段导轨（设计稿 F00 的 `597:4461` 实例）。
///
/// **为什么是 3D 组件而不是 2D 浮层**：这块梯形面板是「浮在场地右侧地面
/// 上的一块屏」，它跟着相机一起透视——底边比顶边宽、行高越靠下越高。用
/// 2D 浮层画只能靠手写梯形路径去**模仿**透视，一旦相机变焦或改机位就
/// 对不上；交给 flame_3d 的相机做透视，几何天然正确。
///
/// 结构：
/// - 一块贴在相机前方 HUD 平面上的竖直面板（[GroundPanelComponent]），纹理由
///   [PhaseRailPainter] 按设计稿逐像素烘焙
/// - 阶段切换时高亮带**滑移**到新行（不是瞬切）：行高本身是透视递增的，
///   所以上下边分别按行边界插值，过渡中带子始终贴合当前所在行的实际高度
///
/// 时长 320ms，与 F03 阶段横幅的 `in 300ms` 同档，两者一起看像同一次转场。
class PhaseRailComponent extends GroundPanelComponent {
  PhaseRailComponent({
    required int turn,
    required DuelPhase phase,
    required super.worldPerDesignPx,
    super.position,
    double displayWidth = PhaseRailGeometry.boxW,
    double displayHeight = PhaseRailGeometry.boxH,
  }) : _painter = PhaseRailPainter(
         turn: turn,
         phase: phase,
       ),
       _displayWidth = displayWidth,
       _displayHeight = displayHeight,
       super(
         designWidth: displayWidth,
         designHeight: displayHeight,
         pixelRatio: 2,
       ) {
    // DuelPhase 枚举含 idle，不能直接拿 phase.index 当“第几个阶段行”；
    // DP 的 index 是 1，但它在导轨里是第 0 行。
    final i = PhaseRailGeometry.indexOf(phase);
    _fromTop = _toTop = _boundAt(i);
    _fromBottom = _toBottom = _boundAt(i + 1);
    _painter
      ..bandTop = _fromTop
      ..bandBottom = _fromBottom
      // 细长条：宽度按实例宽度排版（不压扁字形），行高按实例高度等分。
      ..panelW = displayWidth
      ..panelH = displayHeight;
  }

  /// 实际显示的宽 / 高（设计 px）。
  ///
  /// 设计稿实例盒是 360×470，但需求要求导轨「紧靠场地右边」。场地前缘
  /// 右缘在 x=1390、画布宽 1600，只剩 210px，所以调用方会传入更窄的
  /// [displayWidth]。高度仍取 470（对齐场地竖直占比），只横向压缩。
  double get displayWidth => _displayWidth;
  double get displayHeight => _displayHeight;

  double _displayWidth;
  final double _displayHeight;

  /// 由 [Duel3DGame] 按当前可用宽度设置。
  ///
  /// 只影响绘制宽度与横向缩放；行高、文字位置仍按 360 宽的原始几何，
  /// 所以整块面板是「等比横向压扁」而不是重排。
  void setDisplayWidth(double value) {
    if ((value - _displayWidth).abs() < 0.5) return;
    _displayWidth = value;
    _painter.panelW = _displayWidth;
    markDirty();
  }

  /// 高亮带滑移时长。320ms 与 F03 阶段横幅的 `in 300ms` 同档。
  static const Duration slideDuration = Duration(milliseconds: 320);

  final PhaseRailPainter _painter;

  /// 高亮带上下边（设计稿单位）。行高是透视递增的，所以上下边必须各自
  /// 插值——只插值索引的话，带子经过 70/80 高那几行时会突然变高。
  late double _fromTop, _fromBottom, _toTop, _toBottom;

  /// 0..1 的滑移进度。
  double _t = 1;

  /// 第 [i] 个阶段的**行上边**在贴图里的 y。
  ///
  /// 行 0 是表头（TURN 01），6 个阶段从行 1 开始——所以阶段 [i] 的行是
  /// [i + 1]，漏掉这个 +1 会让高亮带整体上移一整行（文字亮 SP、带子压在
  /// DP 上）。
  double _boundAt(int i) =>
      _displayHeight * (i + 1) / PhaseRailGeometry.rowCount;

  /// 切换阶段：从「当前渲染位置」起滑，连点切阶段时不会先跳回上一行再出发。
  void setPhase(DuelPhase next) {
    if (next == _painter.phase) return;
    final t = Curves.easeInOutCubic.transform(_t);
    _fromTop = _fromTop + (_toTop - _fromTop) * t;
    _fromBottom = _fromBottom + (_toBottom - _fromBottom) * t;
    final i = PhaseRailGeometry.indexOf(next);
    _toTop = _boundAt(i);
    _toBottom = _boundAt(i + 1);
    _t = 0;
    _painter.phase = next;
    _syncBand();
  }

  double get _currentTop =>
      _fromTop + (_toTop - _fromTop) * Curves.easeInOutCubic.transform(_t);

  double get _currentBottom =>
      _fromBottom +
      (_toBottom - _fromBottom) * Curves.easeInOutCubic.transform(_t);

  void _syncBand() {
    _painter
      ..bandTop = _currentTop
      ..bandBottom = _currentBottom;
    markDirty();
  }

  /// 屏幕空间兜底命中：先把面板四角投影出来，只有点在导轨四边形内
  /// 才继续取最近的行。
  ///
  /// 不能只按“离行心最近”判断：主卡组就在导轨旁边，90px 容差会把
  /// 点卡组误判成点阶段行。
  int? hitTestScreen({
    required Vector2 screenPoint,
    required Vector2 viewportSize,
    required Matrix4 viewMatrix,
    required Matrix4 projectionMatrix,
  }) {
    Vector2? project(double x, double z) {
      final world = worldTransformMatrix.transform3(Vector3(x, 0, z));
      return worldToScreen(
        worldPoint: world,
        viewportSize: viewportSize,
        viewMatrix: viewMatrix,
        projectionMatrix: projectionMatrix,
      );
    }

    final hw = worldWidth / 2;
    final hh = worldHeight / 2;
    final corners = <Vector2?>[
      project(-hw, -hh),
      project(hw, -hh),
      project(hw, hh),
      project(-hw, hh),
    ];
    if (corners.any((p) => p == null)) return null;
    final polygon = corners.cast<Vector2>();
    if (!_pointInPolygon(screenPoint, polygon)) return null;

    int? best;
    var bestDist = double.infinity;
    for (var i = 0; i < PhaseRailGeometry.phases.length; i++) {
      // 行 i 的实际行号是 i + 1（0 是表头），行心在局部 z 轴。
      final z =
          ((i + 1.5) / PhaseRailGeometry.rowCount - 0.5) * worldHeight;
      final projected = project(0, z);
      if (projected == null) continue;
      final d = (projected - screenPoint).length;
      if (d < bestDist) {
        bestDist = d;
        best = i;
      }
    }
    return best;
  }

  static bool _pointInPolygon(Vector2 p, List<Vector2> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i];
      final b = poly[j];
      final intersects =
          ((a.y > p.y) != (b.y > p.y)) &&
          (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  @override
  void update(double dt) {
    if (_t < 1) {
      _t = (_t + dt * 1000 / slideDuration.inMilliseconds).clamp(0.0, 1.0);
      _syncBand();
    }
    super.update(dt);
  }

  @override
  void paintComponent(ui.Canvas canvas, ui.Size size) => _painter.paint(canvas);

  /// 射线拾取：返回被点中的**阶段行号**（0 = 抽卡 … 5 = 结束），
  /// 点表头或面板外返回 null。
  ///
  /// 面板是平铺的 PlaneMesh：局部空间里它就是 y=0 的 XZ 矩形，
  /// 所以先反变换到局部、和 y=0 求交，再把 z 映射回设计画布的 y。
  int? hitTest(Ray3D ray) {
    final inv = Matrix4.zero();
    try {
      inv.copyInverse(worldTransformMatrix);
    } on Object {
      return null;
    }
    // transform3 会就地修改入参：这里必须 clone，否则同一根射线交给
    // 后面的卡牌/地砖拾取时已经被换算到导轨局部空间，全部 miss。
    final localOrigin = inv.transform3(ray.origin.clone());
    final localDir = inv.transform3(ray.direction.clone())..normalize();
    if (localDir.y.abs() < 1e-9) return null;
    final t = -localOrigin.y / localDir.y;
    if (t <= 0) return null;
    final hit = localOrigin + localDir * t;
    if (hit.x.abs() > worldWidth / 2 || hit.z.abs() > worldHeight / 2) {
      return null;
    }
    // PlaneMesh 的 v=0 在 -Z 侧，与贴图上边一致。
    final designY = (hit.z / worldHeight + 0.5) * displayHeight;
    final row = (designY / (displayHeight / PhaseRailGeometry.rowCount))
        .floor();
    if (row <= 0 || row > PhaseRailGeometry.rowCount - 1) return null;
    return row - 1;
  }
}
