import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import 'card_component.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

/// 2D 卡面角标/状态覆盖层（[Component]）。
///
/// 与 [CardImage]（卡面）分工，类名沿用 CardBadge 语义：渲染顺序排在
/// 卡面之后，负责 ATK/DEF、警示红点、数量角标、连锁序号以及选中描边/
/// 置灰层。全部使用父卡片坐标与状态。
class CardBadge extends Component {
  CardBadge({
    required this.owner,
    required this.width,
    required this.height,
    required this.radius,
  }) : super(priority: 2);

  final CardComponent owner;
  final double width;
  final double height;
  final double radius;

  static const _selectRingColor = Color(0xFF00F0FF);

  static final _badgeBgPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.82);
  static final _atkBadgeBorderPaint = Paint()
    ..color = const Color(0xFFFF6193).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _defBadgeBorderPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _atkTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFF6193),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _defTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFF00F0FF),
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
  static final _dimPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);
  static final _chainFillPaint = Paint()..color = const Color(0xD90A101A);
  static final _chainBorderPaint = Paint()
    ..color = const Color(0xFFFFD700)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  static final _chainGlowPaint = Paint()
    ..color = const Color(0x59FFD700)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _chainTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFD700),
      fontSize: 12,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );

  static final _banNegatedTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFF1F3),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      height: 1,
    ),
  );
  static final _banDisabledTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFF6E6),
      fontSize: 10,
      fontWeight: FontWeight.w900,
      height: 1,
    ),
  );

  @override
  void render(Canvas canvas) {
    if (width <= 0 || height <= 0) return;
    _paintStats(canvas);
    _paintAlert(canvas);
    _paintCount(canvas);
    _paintBorder(canvas);
    _paintChainBadge(canvas);
    _paintBanOverlay(canvas);
  }

  /// 连锁失败 BAN 覆盖层：压暗卡面 + 危险色外框 + 斜纹封条 + 贯穿斜杠 +
  /// 中心禁止符号与文案（红「发动无效」/ 琥珀「效果无效」）。
  void _paintBanOverlay(Canvas canvas) {
    final failure = owner.chainFailure;
    if (failure == null) return;
    final accent = failure == ChainFailure.negated
        ? const Color(0xFFFF3B5C)
        : const Color(0xFFFFB84D);
    final label = failure == ChainFailure.negated ? '发动无效' : '效果无效';
    // CardBadge 的绘制坐标与 _paintStats/_paintBorder 同一套：卡面左上角
    // 为原点，范围 (0,0)..(width,height)。之前这里误按「以中心为原点」
    // 画（Rect.fromCenter(center: Offset.zero)），整块 BAN 层会向左上
    // 偏移半张卡，浮在卡外面而不是盖在卡上。
    final rect = Rect.fromLTWH(0, 0, width, height);
    final center = Offset(width / 2, height / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(rrect);
    // 压暗卡面（保留卡图可辨认）。
    canvas.drawRect(rect, Paint()..color = const Color(0x99050A12));
    // 斜纹封条质感。
    final stripe = Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..strokeWidth = 5;
    for (var x = -height; x < width + height; x += 12) {
      canvas.drawLine(Offset(x, height), Offset(x + height, 0), stripe);
    }
    // 贯穿斜杠（禁用标志）：左下 → 右上。
    canvas.drawLine(
      Offset(4, height - 6),
      Offset(width - 4, 6),
      Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    // 危险色外框。
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = accent,
    );
    // 中心封条带。
    final bandH = (height * 0.24).clamp(14.0, 22.0).toDouble();
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width - 6, height: bandH),
      const Radius.circular(5),
    );
    canvas.drawRRect(band, Paint()..color = const Color(0xE60A0E18));
    canvas.drawRRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = accent,
    );
    // 禁止符号（圆圈 + 斜杠）。
    final icon = Offset(15, center.dy);
    canvas.drawCircle(
      icon,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = accent,
    );
    canvas.drawLine(
      icon + const Offset(-3.8, -3.8),
      icon + const Offset(3.8, 3.8),
      Paint()
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
    // 文案。
    (failure == ChainFailure.negated
            ? _banNegatedTextPaint
            : _banDisabledTextPaint)
        .render(canvas, label, Vector2(center.dx + 8, center.dy), anchor: Anchor.center);
  }

  void _paintStats(Canvas canvas) {
    if (!owner.showStats ||
        !owner.bodyVisible ||
        owner.faceDown ||
        owner.code <= 0) {
      return;
    }
    final isDefense = owner.statsAreDefense;
    final label = isDefense ? 'DEF' : 'ATK';
    final value = isDefense ? owner.defenseValue : owner.attackValue;
    final text = value == null ? label : '$label $value';
    final paint = isDefense ? _defTextPaint : _atkTextPaint;
    final metrics = paint.getLineMetrics(text);
    final badgeW = metrics.width + 8;
    const badgeH = 13.0;
    final badgeX = width - 2 - badgeW;
    const badgeY = 2.0;
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeX, badgeY, badgeW, badgeH),
      const Radius.circular(4),
    );
    canvas.drawRRect(badgeRect, _badgeBgPaint);
    canvas.drawRRect(
      badgeRect,
      isDefense ? _defBadgeBorderPaint : _atkBadgeBorderPaint,
    );
    paint.render(
      canvas,
      text,
      Vector2(badgeX + badgeW / 2, badgeY + badgeH / 2),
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
    final text = '$value';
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

  void _paintBorder(Canvas canvas) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, width, height),
      Radius.circular(radius),
    );
    final color = owner.borderColor;
    if (color != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = owner.borderWidth,
      );
    } else if (owner.isSelected || owner.isSelectable) {
      final ring = _selectRingColor.withValues(
        alpha: owner.isSelected ? 1.0 : 0.55,
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = owner.isSelected ? 2.0 : 1.5,
      );
    }
    if (owner.dimmed) {
      canvas.drawRRect(rrect, _dimPaint);
    }
  }

  void _paintChainBadge(Canvas canvas) {
    final sampled = owner.chainEffect.sample();
    if (sampled == null) return;
    final order = sampled.order;
    final alpha = sampled.alpha;
    const center = Offset.zero;
    const radius = 11.0;
    canvas.saveLayer(
      Rect.fromCircle(center: center, radius: radius + 6),
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawCircle(center, radius + 2, _chainGlowPaint);
    canvas.drawCircle(center, radius, _chainFillPaint);
    canvas.drawCircle(center, radius, _chainBorderPaint);
    _chainTextPaint.render(
      canvas,
      '$order',
      Vector2(center.dx, center.dy),
      anchor: Anchor.center,
    );
    canvas.restore();
  }
}
