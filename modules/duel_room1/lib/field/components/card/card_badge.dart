import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import 'card_component.dart';

/// 2D 卡面角标组件（[Component]）。
///
/// 表侧怪兽右上角显示星级、阶级或连接值，底部居中显示攻守及升降箭头。
/// 左上角显示连锁序号，顶部显示灵摆刻度，左下角显示指示物总数，
/// 右下角显示超量素材数。牌堆剩余张数由 PileComponent 单独绘制。
///
/// 右上角红点只读取 [CardComponent.alert]。实战中，主阶段空闲指令
/// 包含墓地、除外区或额外卡组的可用动作时，场地层会点亮对应牌堆。
/// 外发光、选中描边、置灰与整卡前景由 [CardForeground] 负责。
class CardBadge extends Component {
  CardBadge({required this.owner, required this.width, required this.height})
    : super(priority: 2);

  final CardComponent owner;
  final double width;
  final double height;

  static final _badgeBgPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.82);
  static final _starBadgeBorderPaint = Paint()
    ..color = DuelTheme.gold.withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _starTextPaint = TextPaint(
    style: const TextStyle(
      color: DuelTheme.gold,
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  // 超量阶级（紫色）与连接值（青蓝）。
  static final _rankBadgeBorderPaint = Paint()
    ..color = const Color(0xFFC3B0FF).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _rankTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFC3B0FF),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _linkBadgeBorderPaint = Paint()
    ..color = const Color(0xFF37E2FF).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _linkTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFF37E2FF),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _atkTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFF6193),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  // 攻守被效果修正时更亮的同色文字 + ↑/↓ 箭头。
  static final _atkChangedTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFA8C6),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _defTextPaint = TextPaint(
    style: const TextStyle(
      color: DuelTheme.accent,
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _defChangedTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFF8FF8FF),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  // 灵摆刻度（左/右）橙金色合并徽标。
  static final _pendulumBadgeBorderPaint = Paint()
    ..color = const Color(0xFFFFCF5C).withValues(alpha: 0.66)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _pendulumTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFCF5C),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  // 底部攻守合并徽标：整枚用中性描边，数值颜色区分攻(粉)/守(青)。
  static final _atkDefBorderPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.28)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _slashTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFB8C4D4),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _alertBorderPaint = Paint()..color = const Color(0xE6080D12);
  static final _alertDotPaint = Paint()..color = const Color(0xFFFF5252);
  static final _countBadgePaint = Paint()..color = const Color(0xD90A101A);
  static final _countTextPaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );
  /// 连锁序号徽标：以设计基准 64×90 的卡体为基准（半径 11、字号 12、描边
  /// 1.6、柔光 blur 6），按当前卡体宽高比等比放大/缩小。
  ///
  /// 手牌在桌面端按 `handScale`（1080 高屏 1.68）重建卡体到 107×151，
  /// 角标若沿用固定像素会显得极小、看不清；场地卡/飞牌维持基准 1.0。
  static final _chainFillPaint = Paint()..color = const Color(0xD90A101A);
  static final _chainBorderPaint = Paint()
    ..color = DuelTheme.gold
    ..style = PaintingStyle.stroke;
  static final _chainGlowPaint = Paint()..color = const Color(0x59FFD700);
  static final _chainTextPaint = TextPaint(
    style: const TextStyle(
      color: DuelTheme.gold,
      fontSize: 12,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );
  static const double _chainBaseRadius = 11;
  static const double _chainBaseBorderWidth = 1.6;
  static const double _chainBaseGlowBlur = 6;
  static const double _chainBaseWidth = 64;
  static const double _chainBaseHeight = 90;
  // 指示物（counter）总数角标：金色，与 3D 版对齐。
  static final _counterBorderPaint = Paint()
    ..color = const Color(0xFFFFC857)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _counterTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFE6A8),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );

  @override
  void render(Canvas canvas) {
    if (width <= 0 || height <= 0) return;
    _paintStats(canvas);
    _paintPendulumScales(canvas);
    _paintAlert(canvas);
    _paintCount(canvas);
    _paintCounters(canvas);
    _paintChainBadge(canvas);
  }

  /// 右上角单枚徽标：星级/阶级/连接值（按怪兽类型三选一，沿用原有配色）；
  /// 攻击/守备合并为底部居中一枚徽标（`1000/0` 形式，攻粉守青）。
  ///
  /// - 星级/阶级/连接值：贴卡面右上角，金色 `★N` / 紫色 `阶N` / 青蓝 `LINKN`。
  /// - 攻守：贴卡片底部居中，`atk/def` 合并显示，攻守相对基础值
  ///   （[CardComponent.baseAttack]/[CardComponent.baseDefense]）有修正时
  ///   对应半段提亮并在末尾追加 ↑/↓ 箭头（如 `3000↑/2500`）。
  void _paintStats(Canvas canvas) {
    if (!owner.showStats ||
        !owner.bodyVisible ||
        owner.faceDown ||
        owner.code <= 0) {
      return;
    }
    _paintKindBadge(canvas);
    _paintAtkDef(canvas);
  }

  /// 右上角单枚等级/阶级/连接值徽标。数值缺失（尚未回填）时不绘制。
  void _paintKindBadge(Canvas canvas) {
    final level = owner.level;
    final rank = owner.rank;
    final linkValue = owner.linkValue;

    final ({String text, TextPaint textPaint, Paint borderPaint})? kind =
        rank != null && rank > 0
        ? (
            text: '阶$rank',
            textPaint: _rankTextPaint,
            borderPaint: _rankBadgeBorderPaint,
          )
        : linkValue != null && linkValue > 0
        ? (
            text: 'LINK$linkValue',
            textPaint: _linkTextPaint,
            borderPaint: _linkBadgeBorderPaint,
          )
        : level != null && level > 0
        ? (
            text: '★$level',
            textPaint: _starTextPaint,
            borderPaint: _starBadgeBorderPaint,
          )
        : null;
    if (kind == null) return;
    const badgeH = 13.0;
    final metrics = kind.textPaint.getLineMetrics(kind.text);
    final badgeW = metrics.width + 8;
    final badgeX = width - 2 - badgeW;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeX, 2, badgeW, badgeH),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, _badgeBgPaint);
    canvas.drawRRect(rect, kind.borderPaint);
    kind.textPaint.render(
      canvas,
      kind.text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  /// 底部居中的攻守合并徽标：`atk/def`，攻粉守青；数值缺失用 `?` 占位。
  /// 相对基础值有修正时对应半段提亮并追加 ↑/↓。
  void _paintAtkDef(Canvas canvas) {
    final atk = owner.attackValue;
    final def = owner.defenseValue;
    final atkChanged =
        atk != null && owner.baseAttack != null && atk != owner.baseAttack;
    final defChanged =
        def != null && owner.baseDefense != null && def != owner.baseDefense;
    final atkText =
        '${atk ?? '?'}${_deltaSuffix(atk, owner.baseAttack)}';
    final defText =
        '${def ?? '?'}${_deltaSuffix(def, owner.baseDefense)}';
    final atkPaint = atkChanged ? _atkChangedTextPaint : _atkTextPaint;
    final defPaint = defChanged ? _defChangedTextPaint : _defTextPaint;
    final slashPaint = _slashTextPaint;

    final atkW = atkPaint.getLineMetrics(atkText).width;
    final slashW = slashPaint.getLineMetrics('/').width;
    final defW = defPaint.getLineMetrics(defText).width;
    // 缩小字号时保持可读，但整枚徽标宽度不得超过卡宽 - 6（极端大数值）。
    final contentW = atkW + slashW + defW;
    final badgeW = (contentW + 10).clamp(24.0, width - 6).toDouble();
    const badgeH = 13.0;
    final badgeX = (width - badgeW) / 2;
    final badgeY = height - badgeH - 3;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeX, badgeY, badgeW, badgeH),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, _badgeBgPaint);
    canvas.drawRRect(rect, _atkDefBorderPaint);

    // 用水平排版逐段绘制，保证 atk / '/' / def 三段颜色一致对齐。
    final baselineY = rect.center.dy;
    var cursorX = badgeX + (badgeW - contentW) / 2;
    atkPaint.render(
      canvas,
      atkText,
      Vector2(cursorX, baselineY),
      anchor: Anchor.centerLeft,
    );
    cursorX += atkW;
    slashPaint.render(
      canvas,
      '/',
      Vector2(cursorX, baselineY),
      anchor: Anchor.centerLeft,
    );
    cursorX += slashW;
    defPaint.render(
      canvas,
      defText,
      Vector2(cursorX, baselineY),
      anchor: Anchor.centerLeft,
    );
  }

  static String _deltaSuffix(int? value, int? base) {
    if (value == null || base == null || value == base) return '';
    return value > base ? '↑' : '↓';
  }

  /// 灵摆刻度：顶部左侧（连锁圆徽标右侧）一枚「左/右」合并徽标。
  void _paintPendulumScales(Canvas canvas) {
    if (!owner.bodyVisible || owner.faceDown || owner.code <= 0) return;
    final l = owner.lscale;
    final r = owner.rscale;
    if (l == null || r == null || l <= 0 || r <= 0) return;
    final text = '$l/$r';
    final metrics = _pendulumTextPaint.getLineMetrics(text);
    const padX = 3.0;
    const badgeH = 12.0;
    final badgeW = metrics.width + padX * 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(12, 2, badgeW, badgeH),
      const Radius.circular(3),
    );
    canvas.drawRRect(rect, _badgeBgPaint);
    canvas.drawRRect(rect, _pendulumBadgeBorderPaint);
    _pendulumTextPaint.render(
      canvas,
      text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  void _paintAlert(Canvas canvas) {
    if (!owner.alert) return;
    final center = Offset(width - 6, 6);
    canvas.drawCircle(center, 5.5, _alertBorderPaint);
    canvas.drawCircle(center, 4.0, _alertDotPaint);
  }

  void _paintCount(Canvas canvas) {
    final value = owner.count;
    if (value == null) return;
    final text = value > 99 ? '99+' : '$value';
    final metrics = _countTextPaint.getLineMetrics(text);
    const padX = 5.0;
    const badgeH = 14.0;
    final badgeW = metrics.width + padX * 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(width - 2 - badgeW, height - badgeH, badgeW, badgeH),
      const Radius.circular(7),
    );
    canvas.drawRRect(rect, _countBadgePaint);
    _countTextPaint.render(
      canvas,
      text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  /// 左下角金色指示物总数徽标（counterType 明细由检视面板展示）。
  void _paintCounters(Canvas canvas) {
    final total = owner.counterTotal;
    if (total <= 0) return;
    final text = total > 99 ? '99+' : '$total';
    final metrics = _counterTextPaint.getLineMetrics(text);
    const padX = 5.0;
    const badgeH = 14.0;
    final badgeW = metrics.width + padX * 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, height - badgeH - 2, badgeW, badgeH),
      const Radius.circular(7),
    );
    canvas.drawRRect(rect, _countBadgePaint);
    canvas.drawRRect(rect, _counterBorderPaint);
    _counterTextPaint.render(
      canvas,
      text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  void _paintChainBadge(Canvas canvas) {
    final sampled = owner.chainEffect.sample();
    if (sampled == null) return;
    final order = sampled.order;
    final alpha = sampled.alpha;
    // 徽标随卡体等比缩放（基准 64×90）：桌面手牌卡体放大到 ~107×151 时
    // 半径/字号/描边/柔光也同步放大，手机缩小时按比例收敛。
    final wScale = width / _chainBaseWidth;
    final hScale = height / _chainBaseHeight;
    final k = ((wScale + hScale) / 2).clamp(0.5, 3.0).toDouble();
    final radius = _chainBaseRadius * k;
    final glowBlur = _chainBaseGlowBlur * k;
    const center = Offset.zero;
    canvas.saveLayer(
      Rect.fromCircle(center: center, radius: radius + glowBlur + 4),
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawCircle(
      center,
      radius + 2 * k,
      _chainGlowPaint..maskFilter = MaskFilter.blur(BlurStyle.normal, glowBlur),
    );
    canvas.drawCircle(center, radius, _chainFillPaint);
    canvas.drawCircle(
      center,
      radius,
      _chainBorderPaint..strokeWidth = _chainBaseBorderWidth * k,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(k);
    _chainTextPaint.render(
      canvas,
      '$order',
      Vector2.zero(),
      anchor: Anchor.center,
    );
    canvas.restore();
    canvas.restore();
  }
}
