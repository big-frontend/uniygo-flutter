import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/extensions.dart' show CanvasExtension;
import 'package:flame/game.dart' show Transform2D;
import 'package:flutter/material.dart' hide Matrix4;
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

import 'card_component.dart';

/// 2D 卡面前景图组件（[Component]）。
///
/// 负责整卡范围的前景视觉层，渲染顺序排在卡面与 [CardBadge] 角标之后：
/// - 外发光层（卡体激活/选中的底层光晕）；
/// - 卡面发光/描边/置灰状态层（选中、可选中、自定义描边、置灰）；
/// - 前景图（当前为连锁失败 BAN 覆盖层：压暗 + 危险色外框 + 斜纹封条 +
///   贯穿斜杠 + 中心禁止符号与文案）；后续其他种类直接在这里扩展绘制。
class CardForeground extends Component {
  CardForeground({
    required this.owner,
    required this.width,
    required this.height,
    required this.radius,
  }) : super(priority: 3);

  final CardComponent owner;
  final double width;
  final double height;
  final double radius;

  static const _banNegatedTextColor = Color(0xFFFFF1F3);
  static const _banDisabledTextColor = Color(0xFFFFF6E6);

  static final _glowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  static final _dimPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);
  static const _selectRingColor = DuelTheme.accent;

  @override
  void render(Canvas canvas) {
    if (width <= 0 || height <= 0) return;
    if (!owner.glowRenderedByParent) renderOuterGlow(canvas);
    _paintState(canvas);
    final failure = owner.chainFailure;
    if (owner.chainDestroyed) {
      _paintChainDestroyOverlay(canvas);
    } else if (failure != null) {
      _paintChainBanOverlay(canvas, failure);
    }
  }

  /// 外发光层：只画在卡体轮廓之外，避免前景层绘制时盖染卡面。
  /// 守备横置时与卡体一起旋转/缩放，保持原来的视觉位置。
  ///
  /// [worldTransform] 为卡体相对当前画布的全局变换（手牌栏父级在屏幕空间
  /// 统一绘制外发光时传入卡体的 `transform`）；为 null 时按组件自身局部绘制
  /// （普通场卡：前景层挂在卡体下，画布已带卡体变换）。
  void renderOuterGlow(Canvas canvas, {Transform2D? worldTransform}) {
    final color = owner.glowColor;
    if (color == null) return;
    // 发光以卡体中心为原点，单位与卡体局部尺寸一致。
    final cardRect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    final cardPath = Path()
      ..addRRect(RRect.fromRectAndRadius(cardRect, Radius.circular(radius)));
    final outerBounds = Path()..addRect(cardRect.inflate(48));
    final outside = Path.combine(
      PathOperation.difference,
      outerBounds,
      cardPath,
    );
    final glow = _glowPaint..color = color;
    canvas.save();
    if (worldTransform != null) {
      // 卡体世界变换：position（卡心）/ 旋转（扇形角）/ 缩放（选中放大）。
      canvas.transform2D(worldTransform);
      canvas.translate(width / 2, height / 2);
    } else {
      canvas.translate(width / 2, height / 2);
      if (owner.rotated) {
        canvas.rotate(math.pi / 2);
        canvas.scale(0.74, 0.74);
      }
    }
    // 柔光模糊半径已在画布坐标系下随世界矩阵缩放，随卡体尺寸一起放大。
    canvas.clipPath(outside);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cardRect.inflate(4), const Radius.circular(8)),
      glow,
    );
    canvas.restore();
  }

  /// 卡面发光/描边/置灰状态层：选中、可选中、自定义边框与置灰覆盖。
  void _paintState(Canvas canvas) {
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

  static const _destroyAccent = Color(0xFFFF7A57);
  static const _destroyPale = Color(0xFFFFE2C4);
  static const _destroyChip = Color(0xD91A1015);
  static const _destroyScrim = Color(0x8C0E090C);

  /// 连锁失败后被破坏的裂纹冲击覆盖层：轻压暗卡面 + 中心辐射裂纹与碎屑 +
  /// 珊瑚色外框 + 中心「破坏」章；不再画斜杠与禁止符号，避免和 BAN 混淆。
  void _paintChainDestroyOverlay(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, width, height);
    final center = rect.center;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    Offset p(double nx, double ny) => Offset(width * nx, height * ny);
    // 以场地卡宽 66 为基准等比缩放：飞牌在屏幕空间尺寸更大（已乘相机
    // zoom），所有描边/字号/间距必须跟随卡宽，避免移动时视觉变小。
    final unit = width / 66.0;
    final hotWidth = 1.4 * unit;
    final darkWidth = hotWidth * 2.4;
    final paleWidth = 0.6 * unit;
    final darkPaint = Paint()
      ..color = const Color(0xCC150B10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = darkWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final hotPaint = Paint()
      ..color = _destroyAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = hotWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final palePaint = Paint()
      ..color = _destroyPale.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = paleWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Path pathOf(List<Offset> pts) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      return path;
    }

    final cracks = <List<Offset>>[
      [
        p(.5, .5),
        p(.364, .375),
        p(.409, .281),
        p(.288, .208),
        p(.333, .115),
      ],
      [
        p(.5, .5),
        p(.652, .406),
        p(.621, .302),
        p(.742, .24),
        p(.712, .125),
      ],
      [
        p(.5, .5),
        p(.394, .615),
        p(.439, .719),
        p(.318, .833),
        p(.348, .958),
      ],
      [
        p(.5, .5),
        p(.667, .604),
        p(.621, .708),
        p(.758, .813),
        p(.742, .938),
      ],
    ];
    final branches = <List<Offset>>[
      [p(.364, .375), p(.197, .354)],
      [p(.621, .302), p(.818, .323)],
      [p(.439, .719), p(.258, .688)],
      [p(.621, .708), p(.803, .729)],
    ];
    final shards = <List<Offset>>[
      [p(.303, .104), p(.417, .125), p(.341, .182)],
      [p(.652, .125), p(.758, .188), p(.652, .198)],
      [p(.182, .708), p(.318, .75), p(.227, .802)],
      [p(.697, .813), p(.803, .771), p(.773, .854)],
    ];

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(rect, Paint()..color = _destroyScrim);
    for (final pts in cracks) {
      final path = pathOf(pts);
      canvas.drawPath(path, darkPaint);
      canvas.drawPath(path, hotPaint);
      canvas.drawPath(path, palePaint);
    }
    final branchHot = Paint()
      ..color = _destroyAccent.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = hotWidth * 0.55
      ..strokeCap = StrokeCap.round;
    for (final pts in branches) {
      final path = pathOf(pts);
      canvas.drawPath(path, darkPaint..strokeWidth = hotWidth * 1.6);
      canvas.drawPath(path, branchHot);
    }
    darkPaint.strokeWidth = darkWidth;
    final shardPaint = Paint()..color = _destroyAccent.withValues(alpha: 0.92);
    for (final pts in shards) {
      canvas.drawPath(Path()..addPolygon(pts, true), shardPaint);
    }
    canvas.restore();

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1 * unit), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * unit
        ..color = _destroyAccent,
    );

    final stampW = width * 0.74;
    final stampH = height * 0.17;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.07);
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: stampW, height: stampH),
      Radius.circular(4 * unit),
    );
    canvas.drawRRect(band, Paint()..color = _destroyChip);
    canvas.drawRRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * unit
        ..color = _destroyAccent,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: '破坏',
        style: TextStyle(
          color: _destroyPale,
          fontSize: 11 * unit,
          fontWeight: FontWeight.w900,
          height: 1,
          letterSpacing: 2 * unit,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2 + unit, -tp.height / 2));
    canvas.restore();
  }

  /// 连锁失败 BAN 覆盖层：压暗卡面 + 危险色外框 + 斜纹封条 + 贯穿斜杠 +
  /// 中心禁止符号与文案（红「发动无效」/ 琥珀「效果无效」）。
  void _paintChainBanOverlay(Canvas canvas, ChainFailure failure) {
    final accent = failure == ChainFailure.negated
        ? const Color(0xFFFF3B5C)
        : DuelTheme.warning;
    final label = failure == ChainFailure.negated ? '发动无效' : '效果无效';
    // 绘制坐标与 CardBadge 同一套：卡面左上角为原点，范围 (0,0)..(width,height)。
    final rect = Rect.fromLTWH(0, 0, width, height);
    final center = Offset(width / 2, height / 2);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    // 飞牌在屏幕空间尺寸已乘相机 zoom；固定字号/描边会在移动时显得变小，
    // 这里统一按卡宽等比缩放，保证与场上的相对尺寸一致。
    final unit = width / 66.0;
    canvas.save();
    canvas.clipRRect(rrect);
    // 压暗卡面（保留卡图可辨认）。
    canvas.drawRect(rect, Paint()..color = const Color(0x99050A12));
    // 斜纹封条质感。
    final stripe = Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..strokeWidth = 5 * unit;
    for (var x = -height; x < width + height; x += 12 * unit) {
      canvas.drawLine(Offset(x, height), Offset(x + height, 0), stripe);
    }
    // 贯穿斜杠（禁用标志）：左下 → 右上。
    canvas.drawLine(
      Offset(4 * unit, height - 6 * unit),
      Offset(width - 4 * unit, 6 * unit),
      Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..strokeWidth = 2.4 * unit
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
    // 危险色外框。
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1 * unit), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * unit
        ..color = accent,
    );
    // 中心封条带。
    final bandH = height * 0.24;
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: width - 6 * unit, height: bandH),
      Radius.circular(5 * unit),
    );
    canvas.drawRRect(band, Paint()..color = const Color(0xE60A0E18));
    canvas.drawRRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * unit
        ..color = accent,
    );
    // 禁止符号（圆圈 + 斜杠）。
    final icon = Offset(15 * unit, center.dy);
    canvas.drawCircle(
      icon,
      5.5 * unit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * unit
        ..color = accent,
    );
    canvas.drawLine(
      icon + Offset(-3.8 * unit, -3.8 * unit),
      icon + Offset(3.8 * unit, 3.8 * unit),
      Paint()
        ..strokeWidth = 1.8 * unit
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
    // 文案。
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: failure == ChainFailure.negated
              ? _banNegatedTextColor
              : _banDisabledTextColor,
          fontSize: 10 * unit,
          fontWeight: FontWeight.w900,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx + 8 * unit - tp.width / 2, center.dy - tp.height / 2));
  }
}
