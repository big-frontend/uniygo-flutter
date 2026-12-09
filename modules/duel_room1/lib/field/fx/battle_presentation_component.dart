import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:duelink/duelink.dart' show POS_DEFENSE;
import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import 'package:biz/duel/states/duel_effect_state.dart';
import 'package:biz/duel/states/field_zone_key.dart';
import 'package:duel_room1/field/fx/beam_energy_shader.dart';
import 'package:duel_room1/field/models/flame_field_snapshot.dart';
import 'package:duel_room1/field/duel_field_game.dart';

/// 攻击宣言 / 战斗演出的纯表现层：光束、弹丸、受击冲击圈与攻守信息牌。
///
/// 由快照的 [FlameFieldSnapshot.battlePresentation] 与 damage step 标记
/// 驱动，组件本身不产生任何对局事实；攻守位置不变时复用 beam path /
/// shader / PathMetric，只在位置变化时重建。
class BattlePresentationComponent extends Component
    with HasGameReference<DuelFieldGame> {
  static final _namePaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 10,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
    ),
  );

  static final _valuePaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 11,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );

  double _elapsed = 0;
  double _impactTime = 0;
  BattlePresentation? _lastPresentation;
  bool _wasInDamageStep = false;

  // ── 光束渲染缓存 ──
  // path / 渐变 shader / PathMetric 仅在攻守双方位置变化时重建，
  // 避免每帧 LinearGradient.createShader + path.computeMetrics()。
  static const _beamGradient = LinearGradient(
    colors: [
      Color(0x00FFF6AA),
      Color(0xBBFFF6AA),
      Color(0xFFF67B4B),
      Color(0xB900F0FF),
      Color(0x0000F0FF),
    ],
    stops: [0, 0.2, 0.5, 0.8, 1],
  );
  Path? _beamPath;
  Shader? _beamShader;
  ui.PathMetric? _beamMetric;
  double _beamStartX = double.nan;
  double _beamStartY = double.nan;
  double _beamEndX = double.nan;
  double _beamEndY = double.nan;

  // ── 片元着色器光束缓存 ──
  // 光束三点（二次贝塞尔）与覆盖光晕的包围矩形，随攻守位置一起缓存，
  // 只作为 uniform 的入参来源，不在热路径重建。
  Offset _beamFrom = Offset.zero;
  Offset _beamControl = Offset.zero;
  Offset _beamTo = Offset.zero;
  Rect? _beamEnergyRect;

  /// 着色器光束的画笔：一次 drawRect 铺满包围盒，uniform 每帧更新。
  final Paint _beamEnergyPaint = Paint();

  // 动态 pulse 线宽留在热路径：复用 Paint，每帧只改 strokeWidth/shader。
  final Paint _beamGlowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _beamCorePaint = Paint()
    ..color = const Color(0xFFFFF6D6).withValues(alpha: 0.95)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 3.2;
  static final _projectileGlowPaint = Paint()
    ..color = const Color(0xFFFFF6D6)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  static final _projectileCorePaint = Paint()..color = const Color(0xFFFF7A59);

  /// 当前状态快照（widget 层经游戏推入）。
  FlameFieldSnapshot get _snapshot => game.snapshot;

  BattlePresentationComponent() : super(priority: 30);

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;

    final presentation = _snapshot.battlePresentation;
    if (!identical(_lastPresentation, presentation)) {
      _lastPresentation = presentation;
      _impactTime = 0;
    }

    if (_snapshot.inDamageStep) {
      _impactTime += dt;
    } else if (_wasInDamageStep) {
      _impactTime = 0;
    }
    _wasInDamageStep = _snapshot.inDamageStep;
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final presentation = _snapshot.battlePresentation;
    if (presentation == null) return;

    final attacker = game.worldPositionForZoneKey(presentation.attackerZoneKey);
    if (attacker == null) return;

    final defender = presentation.defenderZoneKey == null
        ? _directAttackTarget(presentation.attackerZoneKey)
        : game.worldPositionForZoneKey(presentation.defenderZoneKey!);
    if (defender == null) return;

    final start = Offset(attacker.x, attacker.y);
    final end = Offset(defender.x, defender.y);
    final path = _beamPathFor(start, end);

    _drawFocus(
      canvas,
      center: start,
      color: const Color(0xFFFF7A59),
      radius: _snapshot.inDamageStep ? 54 : 42,
      intensity: _snapshot.inDamageStep ? 1.0 : 0.72,
    );

    if (!presentation.isDirectAttack) {
      _drawFocus(
        canvas,
        center: end,
        color: const Color(0xFF00F0FF),
        radius: _snapshot.inDamageStep ? 54 : 42,
        intensity: _snapshot.inDamageStep ? 1.0 : 0.72,
      );
    }

    _drawBeam(canvas, path);
    _drawProjectile(canvas, path);
    if (_snapshot.inDamageStep) {
      _drawImpact(canvas, end, presentation.isDirectAttack);
    }

    // 数值未知（里侧守备等只能显示「?」）时整块信息牌不画：
    // 占位提示没有信息量，反而是视觉噪音。
    final attackerValue = _battleValueLabel(
      presentation.attackerAttack,
      presentation.attackerDefense,
      presentation.attackerPosition,
    );
    if (attackerValue != null) {
      _drawInfoPlate(
        canvas,
        anchor: start,
        alignRight: _slotBelongsToSelf(presentation.attackerZoneKey),
        title: presentation.attackerName,
        value: attackerValue,
        accent: const Color(0xFFFF7A59),
      );
    }

    if (presentation.isDirectAttack) {
      _drawDirectLabel(canvas, end);
      return;
    }

    final defenderValue = _battleValueLabel(
      presentation.defenderAttack,
      presentation.defenderDefense,
      presentation.defenderPosition,
    );
    if (defenderValue != null) {
      _drawInfoPlate(
        canvas,
        anchor: end,
        alignRight: !_slotBelongsToSelf(presentation.defenderZoneKey!),
        title: presentation.defenderName ?? '怪兽',
        value: defenderValue,
        accent: const Color(0xFF00F0FF),
      );
    }
  }

  /// 直接攻击的目标点：攻击方的「棋盘坐标 x」+ 越过底/顶行的 y。
  /// 无 3D 投影，棋盘坐标即世界坐标，直接返回。
  Vector2? _directAttackTarget(String attackerZoneKey) {
    final board = game.boardPositionForZoneKey(attackerZoneKey);
    if (board == null) return null;
    final towardTop = _slotBelongsToSelf(attackerZoneKey);
    final targetY = towardTop
        ? -DuelFieldLayout.stY - 72
        : DuelFieldLayout.stY + 72;
    return Vector2(board.x, targetY);
  }

  /// 攻守位置不变时复用缓存的 beam path（同时刷新渐变 shader、PathMetric、
  /// 着色器 uniform 入参与包围矩形）。
  Path _beamPathFor(Offset start, Offset end) {
    var path = _beamPath;
    if (path == null ||
        start.dx != _beamStartX ||
        start.dy != _beamStartY ||
        end.dx != _beamEndX ||
        end.dy != _beamEndY) {
      _beamStartX = start.dx;
      _beamStartY = start.dy;
      _beamEndX = end.dx;
      _beamEndY = end.dy;
      final control = _beamControlPoint(start, end);
      path = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
      _beamPath = path;
      _beamShader = _beamGradient.createShader(path.getBounds().inflate(24));
      _beamMetric = path.computeMetrics().firstOrNull;

      // 着色器光束：缓存三点 + 覆盖整条弧线与光晕余量的包围矩形。
      _beamFrom = start;
      _beamControl = control;
      _beamTo = end;
      _beamEnergyRect = path.getBounds().inflate(_beamEnergyMargin);
    }
    return path;
  }

  /// 着色器包围盒相对光斑的外扩余量：覆盖辉光半径（6*pulse + 14）+ 抗锯齿。
  static const double _beamEnergyMargin = 32;

  bool _slotBelongsToSelf(String slotId) {
    return parseZoneKey(slotId)?.controller == _snapshot.myController;
  }

  Offset _beamControlPoint(Offset start, Offset end) {
    final midX = (start.dx + end.dx) / 2;
    final midY = (start.dy + end.dy) / 2;
    final travelUp = end.dy < start.dy;
    return Offset(midX, midY + (travelUp ? -26 : 26));
  }

  /// 光束绘制入口：着色器就绪时走「矩形 + FragmentShader」，否则保持原渐变描边。
  ///
  /// 两条路径的配色与 pulse 线宽变化一致，只是着色器版本额外提供沿光束流动的
  /// 能量条纹、脉冲波前与解析辉光。
  void _drawBeam(Canvas canvas, Path path) {
    final pulse = 0.82 + (math.sin(_elapsed * 8) * 0.18);

    // 首次调用触发异步加载；未就绪/加载失败时 isReady 为 false，直接回退。
    final BeamEnergyShader energy = BeamEnergyShader.instance;
    energy.ensureLoaded();
    final rect = _beamEnergyRect;
    if (energy.isReady && rect != null) {
      _drawBeamByShader(canvas, energy, rect, pulse);
      return;
    }
    _drawBeamByGradient(canvas, path, pulse);
  }

  /// 回退路径：与原实现逐字一致（渐变描边 + 14 模糊外层 + 白色内核）。
  void _drawBeamByGradient(Canvas canvas, Path path, double pulse) {
    canvas.drawPath(
      path,
      _beamGlowPaint
        ..shader = _beamShader
        ..strokeWidth = 12 * pulse,
    );

    canvas.drawPath(path, _beamCorePaint);
  }

  /// 着色器路径：一次 [Canvas.drawRect] 铺满整条光束的包围盒。
  ///
  /// 描边的几何不携带沿路径的参数化，片元里拿不到光束进度，所以改由着色器
  /// 自己根据 start/control/end 求最近点与进度 t；Dart 侧每帧只更新 uniform。
  void _drawBeamByShader(
    Canvas canvas,
    BeamEnergyShader energy,
    Rect rect,
    double pulse,
  ) {
    final halfWidth = 6 * pulse;
    energy.update(
      rect: rect,
      start: _beamFrom,
      control: _beamControl,
      end: _beamTo,
      time: _elapsed,
      halfWidth: halfWidth,
      // 与原 MaskFilter.blur(14) + 12*pulse 描边的视觉范围对齐。
      glowRadius: halfWidth + 14,
      intensity: _snapshot.inDamageStep ? 1 : 0.94,
    );
    // 核心白热、辉光、流动条纹全部由着色器产出，这里只铺这一次矩形。
    canvas.drawRect(rect, _beamEnergyPaint..shader = energy.shader);
  }

  @override
  void onHotReload() {
    super.onHotReload();
    // 热重载后 FragmentProgram 可能失效：丢弃 shader 缓存与渐变 shader，
    // 下一帧按需重新加载 / 重建（失败则继续走渐变回退）。
    BeamEnergyShader.instance.invalidate();
    _beamPath = null;
    _beamShader = null;
    _beamMetric = null;
    _beamEnergyRect = null;
  }

  void _drawProjectile(Canvas canvas, Path path) {
    // PathMetric 随 path 缓存（见 _beamPathFor），每条 path 只取一次。
    final metric = _beamMetric;
    if (metric == null) return;
    final progress = (_elapsed * 1.9) % 1;
    final tangent = metric.getTangentForOffset(metric.length * progress);
    if (tangent == null) return;

    canvas.drawCircle(tangent.position, 8, _projectileGlowPaint);
    canvas.drawCircle(tangent.position, 3.4, _projectileCorePaint);
  }

  void _drawImpact(Canvas canvas, Offset center, bool isDirectAttack) {
    final pulse = (_impactTime * 3.8).clamp(0.0, 1.8).toDouble();
    final coreColor = isDirectAttack
        ? const Color(0xFFFFC857)
        : const Color(0xFF00F0FF);
    final outerRadius = 18 + (pulse * 28);

    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..color = coreColor.withValues(alpha: (0.34 - pulse * 0.12).clamp(0, 1))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      center,
      14,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
  }

  void _drawFocus(
    Canvas canvas, {
    required Offset center,
    required Color color,
    required double radius,
    required double intensity,
  }) {
    final glowAlpha = (0.18 + math.sin(_elapsed * 6).abs() * 0.18) * intensity;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color.withValues(alpha: glowAlpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawCircle(
      center,
      radius - 10,
      Paint()
        ..color = color.withValues(alpha: 0.5 * intensity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  void _drawInfoPlate(
    Canvas canvas, {
    required Offset anchor,
    required bool alignRight,
    required String title,
    required String value,
    required Color accent,
  }) {
    final titleMetrics = _namePaint.getLineMetrics(title);
    final valueMetrics = _valuePaint.getLineMetrics(value);
    final width = math.max(titleMetrics.width, valueMetrics.width) + 20;
    const height = 34.0;
    final dx = alignRight ? anchor.dx - width - 48 : anchor.dx + 48;
    final dy = anchor.dy - 20;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(dx, dy, width, height),
      const Radius.circular(10),
    );

    canvas.drawRRect(rect, Paint()..color = const Color(0xD9111722));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRect(
      Rect.fromLTWH(dx + 8, dy + height - 6, width - 16, 2),
      Paint()..color = accent.withValues(alpha: 0.85),
    );

    _namePaint.render(
      canvas,
      title,
      Vector2(dx + 10, dy + 8),
      anchor: Anchor.topLeft,
    );
    _valuePaint.render(
      canvas,
      value,
      Vector2(dx + 10, dy + 19),
      anchor: Anchor.topLeft,
    );
  }

  void _drawDirectLabel(Canvas canvas, Offset center) {
    const label = 'DIRECT';
    final metrics = _valuePaint.getLineMetrics(label);
    final width = metrics.width + 18;
    const height = 24.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy - 34),
        width: width,
        height: height,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xD9FFC857));
    _valuePaint.render(
      canvas,
      label,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  /// 信息牌的数值文案；应显示的数值未知时返回 null（调用方整块不画，
  /// 不再输出「ATK ?」「DEF ?」占位）。
  String? _battleValueLabel(int? attack, int? defense, int? position) {
    final isDefense = position != null && (position & POS_DEFENSE) != 0;
    if (isDefense) {
      final d = defense;
      return d == null ? null : 'DEF $d';
    }
    final a = attack;
    return a == null ? null : 'ATK $a';
  }
}
