import 'package:duelink/duelink.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_effects.dart';
import 'package:duel_room1/field/components/phase_rail/phase_rail_layout.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 当前阶段为金色，可直接切换的阶段以青色高亮。
class PhaseRailComponent extends PositionComponent
    with TapCallbacks, HasGameReference<DuelFieldGame> {
  void Function(int)? onPhaseTap;
  bool Function(int)? enabledGetter;

  /// 投降按钮点击回调（页面侧弹确认框后 surrender）。
  VoidCallback? onSurrenderTap;

  /// 投降按钮可用性（对局中且非观战，页面注入）。
  bool Function()? surrenderEnabledGetter;

  /// 当前阶段（直读游戏缓存的领域状态）。
  DuelPhase get _phase => game.statusState.phase;

  /// 轨道四周为辉光/底色预留的边距。
  static const _haloMargin = 10.0;

  static const _accent = DuelTheme.accent;

  // ── 渲染缓存 ──
  static final _dockFillPaint = Paint()..color = DuelTheme.panelGlass;
  static final _dockBorderPaint = Paint()
    ..color = DuelTheme.brass.withAlpha(127)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _connectorPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.10)
    ..strokeWidth = 1.5;

  static final _futureFillPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.35);
  static final _futureBorderPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.12)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _pastFillPaint = Paint()
    ..color = _accent.withValues(alpha: 0.14);
  static final _pastBorderPaint = Paint()
    ..color = _accent.withValues(alpha: 0.40)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _activePhasePaint = Paint()..color = DuelTheme.gold;
  static final _currentFillPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);
  static final _currentBorderPaint = Paint()
    ..color = _accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;

  final PhaseRailEffects _effects = PhaseRailEffects();

  static final _futureTextPaint = TextPaint(
    style: TextStyle(
      color: DuelTheme.textSecondary,
      fontSize: 10,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 1.0,
    ),
  );
  static final _pastTextPaint = TextPaint(
    style: TextStyle(
      color: _accent.withValues(alpha: 0.80),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 1.0,
    ),
  );
  static final _currentTextPaint = TextPaint(
    style: const TextStyle(
      color: DuelTheme.background,
      fontSize: 11,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 1.0,
    ),
  );

  final _available = <int>{};
  bool _surrenderEnabled = false;

  /// 上次锚点位置标量：未变则不重新赋值。
  double _lastAnchorX = double.nan;
  double _lastAnchorY = double.nan;

  PhaseRailComponent()
    : super(
        anchor: Anchor.center,
        size: Vector2(
          PhaseRailLayout.turnBadgeWidth + _haloMargin * 2,
          PhaseRailLayout.totalHeight + _haloMargin * 2,
        ),
      );

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _syncPosition();
    _refreshEnabled();
  }

  /// 快照变更后由场景调用：刷新可点击态
  /// （阶段文本固定六个短码，无需重测字号）。
  void notifyStateChanged() {
    if (!isLoaded) return;
    _refreshEnabled();
  }

  void _refreshEnabled() {
    _available.clear();
    for (var i = 0; i < PhaseRailLayout.phases.length; i++) {
      if (enabledGetter?.call(i) == true) _available.add(i);
    }
    _surrenderEnabled = surrenderEnabledGetter?.call() ?? false;
  }

  void _syncPosition() {
    // centerY 定位我方侧的胶囊区，centerShift 补偿顶部/底部附件，
    // 使整块底板的下沿对齐我方场地底边。
    final anchor = Vector2(
      PhaseRailLayout.centerX + game.columnExtension,
      PhaseRailLayout.centerY + PhaseRailLayout.centerShift,
    );
    if (anchor.x == _lastAnchorX && anchor.y == _lastAnchorY) return;
    _lastAnchorX = anchor.x;
    _lastAnchorY = anchor.y;
    position = anchor;
    scale = Vector2.all(1.0);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _effects.update(dt);
    _syncPosition();
  }

  @override
  void render(Canvas canvas) {
    canvas.save();
    // 上半段（胶囊区）仍按 centerY 居中绘制：组件中心被按钮下移，
    // 这里反向平移回去。
    canvas.translate(size.x / 2, size.y / 2 - PhaseRailLayout.centerShift);

    final count = PhaseRailLayout.phases.length;
    final currentIndex = PhaseRailLayout.orderIndex(_phase);

    // 1. 整条轨道的底板（含顶端投降按钮/顶部徽章与阶段区，
    // 提升在棋盘上的可读性）。
    final dockRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, PhaseRailLayout.centerShift),
        width: PhaseRailLayout.turnBadgeWidth + 8,
        height: PhaseRailLayout.totalHeight + 8,
      ),
      const Radius.circular(9),
    );
    canvas.drawRRect(dockRect, _dockFillPaint);
    canvas.drawRRect(dockRect, _dockBorderPaint);

    // 2. 首尾节点间的连接线。
    canvas.drawLine(
      Offset(0, PhaseRailLayout.pillCenterY(0)),
      Offset(0, PhaseRailLayout.pillCenterY(count - 1)),
      _connectorPaint,
    );

    // 3. 逐节点绘制阶段胶囊。
    for (var i = 0; i < count; i++) {
      final centerY = PhaseRailLayout.pillCenterY(i);
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(0, centerY),
          width: PhaseRailLayout.pillWidth,
          height: PhaseRailLayout.pillHeight,
        ),
        const Radius.circular(4),
      );
      if (i == currentIndex) {
        _renderCurrentPill(canvas, pill);
      } else if (_available.contains(i)) {
        canvas.drawRRect(
          pill,
          _effects.glowPaint..color = _accent.withValues(alpha: _effects.pulse),
        );
        _renderStyledPill(
          canvas,
          pill,
          _currentFillPaint,
          _currentBorderPaint,
          _pastTextPaint,
          i,
        );
      } else if (currentIndex >= 0 && i < currentIndex) {
        _renderStyledPill(
          canvas,
          pill,
          _pastFillPaint,
          _pastBorderPaint,
          _pastTextPaint,
          i,
        );
      } else {
        _renderStyledPill(
          canvas,
          pill,
          _futureFillPaint,
          _futureBorderPaint,
          _futureTextPaint,
          i,
        );
      }
    }

    // 4. 顶部回合徽章（T{n} · 我方/对方）。
    _renderTurnBadge(canvas);

    _renderSurrenderButton(canvas);

    canvas.restore();
  }

  // 危险操作红色系（与青色 chrome 区分）。
  static const _danger = Color(0xFFFF4B5C);

  static final _surrenderDisabledTextPaint = TextPaint(
    style: TextStyle(
      color: DuelTheme.textSecondary,
      fontSize: 10,
      fontWeight: FontWeight.w900,
      fontFamily: 'Noto Sans SC',
    ),
  );
  static final _surrenderEnabledTextPaint = TextPaint(
    style: const TextStyle(
      color: _danger,
      fontSize: 10,
      fontWeight: FontWeight.w900,
      fontFamily: 'Noto Sans SC',
    ),
  );

  /// 投降按钮：可用时红色呼吸辉光 + 红边红字；观战/已结束暗色降级。
  void _renderSurrenderButton(Canvas canvas) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, PhaseRailLayout.surrenderButtonCenterY),
        width: PhaseRailLayout.surrenderButtonWidth,
        height: PhaseRailLayout.surrenderButtonHeight,
      ),
      const Radius.circular(PhaseRailLayout.surrenderButtonHeight / 2),
    );
    if (_surrenderEnabled) {
      final pulse = _effects.pulse;
      canvas.drawRRect(
        rect,
        _effects.glowPaint..color = _danger.withValues(alpha: pulse),
      );
      canvas.drawRRect(rect, _currentFillPaint);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = _danger
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    } else {
      canvas.drawRRect(rect, _futureFillPaint);
      canvas.drawRRect(rect, _futureBorderPaint);
    }
    (_surrenderEnabled
            ? _surrenderEnabledTextPaint
            : _surrenderDisabledTextPaint)
        .render(
          canvas,
          '投降',
          Vector2(0, PhaseRailLayout.surrenderButtonCenterY),
          anchor: Anchor.center,
        );
  }

  static final _turnTextSelfPaint = TextPaint(
    style: const TextStyle(
      color: _accent,
      fontSize: 9,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 0.6,
    ),
  );
  static final _turnTextOppPaint = TextPaint(
    style: const TextStyle(
      color: DuelTheme.rose,
      fontSize: 9,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      letterSpacing: 0.6,
    ),
  );

  /// 顶部回合徽章：第几回合 + 当前行动方。我方回合青色描边/文字，
  /// 对方回合粉红；turnCount 未下发（0）时徽章整体降级为暗色。
  void _renderTurnBadge(Canvas canvas) {
    final status = game.statusState;
    final isMyTurn = status.currentPlayer == game.boardState.myController;
    final active = status.turnCount > 0;
    final accent = isMyTurn ? _accent : DuelTheme.rose;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, PhaseRailLayout.turnBadgeCenterY),
        width: PhaseRailLayout.turnBadgeWidth,
        height: PhaseRailLayout.turnBadgeHeight,
      ),
      const Radius.circular(PhaseRailLayout.turnBadgeHeight / 2),
    );
    canvas.drawRRect(
      rect,
      Paint()..color = Colors.black.withValues(alpha: active ? 0.55 : 0.35),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = active ? accent : Colors.white.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 1.4 : 1.0,
    );
    final label = active
        ? 'T${status.turnCount} · ${isMyTurn ? '我方' : '对方'}'
        : '--';
    (isMyTurn ? _turnTextSelfPaint : _turnTextOppPaint).render(
      canvas,
      label,
      Vector2(0, PhaseRailLayout.turnBadgeCenterY),
      anchor: Anchor.center,
    );
  }

  void _renderStyledPill(
    Canvas canvas,
    RRect pill,
    Paint fill,
    Paint border,
    TextPaint textPaint,
    int index,
  ) {
    canvas.drawRRect(pill, fill);
    canvas.drawRRect(pill, border);
    textPaint.render(
      canvas,
      PhaseRailLayout.shortLabels[index],
      Vector2(pill.center.dx, pill.center.dy),
      anchor: Anchor.center,
    );
  }

  void _renderCurrentPill(Canvas canvas, RRect pill) {
    const pulse = 0.22;
    canvas.drawRRect(
      pill,
      _effects.glowPaint..color = _accent.withValues(alpha: pulse),
    );
    canvas.drawRRect(pill, _activePhasePaint);
    _currentTextPaint.render(
      canvas,
      PhaseRailLayout.shortLabels[PhaseRailLayout.orderIndex(_phase)],
      Vector2(pill.center.dx, pill.center.dy),
      anchor: Anchor.center,
    );
  }

  /// 把按钮的世界 y 中心换算成组件本地 y（渲染时反向平移了
  /// centerShift，命中区做同一换算）。
  double _localCenterY(double worldCenterY) =>
      size.y / 2 - PhaseRailLayout.centerShift + worldCenterY;

  bool _inRect(Vector2 p, double worldCenterY, double width, double height) {
    final visualRect = Rect.fromCenter(
      center: Offset(size.x / 2, _localCenterY(worldCenterY)),
      width: width,
      height: height,
    );
    final hitRect = PhaseRailLayout.hitRectForVisual(
      visualRect,
      screenScale: game.camera.viewfinder.zoom,
    );
    return hitRect.contains(Offset(p.x, p.y));
  }

  // 小屏上扩大横向热区，纵向按相邻阶段的中线分界，避免误点结束回合。
  int? _phaseAt(Vector2 point) {
    final stride = PhaseRailLayout.pillHeight + PhaseRailLayout.pillSpacing;
    final index =
        ((point.y - _localCenterY(PhaseRailLayout.pillCenterY(0))) / stride)
            .round();
    if (index < 0 || index >= PhaseRailLayout.phases.length) return null;
    return _inRect(
          point,
          PhaseRailLayout.pillCenterY(index),
          PhaseRailLayout.pillWidth,
          stride,
        )
        ? index
        : null;
  }

  @override
  bool containsLocalPoint(Vector2 point) =>
      _phaseAt(point) != null ||
      _inRect(
        point,
        PhaseRailLayout.surrenderButtonCenterY,
        PhaseRailLayout.surrenderButtonWidth,
        PhaseRailLayout.surrenderButtonHeight,
      );

  @override
  void onTapUp(TapUpEvent event) {
    final p = event.localPosition;
    final index = _phaseAt(p);
    if (index != null) {
      if (_available.contains(index) && enabledGetter?.call(index) == true) {
        onPhaseTap?.call(index);
      }
      return;
    }
    if (_surrenderEnabled &&
        _inRect(
          p,
          PhaseRailLayout.surrenderButtonCenterY,
          PhaseRailLayout.surrenderButtonWidth,
          PhaseRailLayout.surrenderButtonHeight,
        )) {
      onSurrenderTap?.call();
    }
  }
}
