import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/components/card_image3d.dart';

import 'texture_plane_component.dart';

/// 3D 卡面前景图组件（[Component3D] 容器）。
///
/// 位于卡面与 [CardBadge] 角标之上，统一承载整卡范围的前景视觉层：
/// - 外发光层：卡体外围柔光（已选中时的亮青外发光，或外部 glowColor）；
/// - 卡面发光/整卡描边高亮：选中、可选中、悬停、连锁失败时的描边高亮；
/// - 前景图：当前为连锁失败 BAN 覆盖层（发动无效=红 / 效果无效=琥珀）。
///
/// 遮罩/BAN 贴图通过 CardTextureCache 按 key 跨卡共享。
class CardForeground extends Component3D {
  CardForeground({required Vector2 size, required Vector3 position})
    : _cardSize = size,
      super(position: position) {
    _outerGlow = TexturePlaneComponent(
      size: Vector2(size.x + _glowMargin * 2, size.y + _glowMargin * 2),
      position: Vector3(0, 0, 0),
    );
    _highlight = TexturePlaneComponent(
      size: size,
      position: Vector3(0, 0.001, 0),
    );
    _ban = TexturePlaneComponent(size: size, position: Vector3(0, 0.002, 0));
  }

  /// 与 2D 外发光柔光范围一致：256 卡图外留约 96px 的柔光区。
  static const double _glowMargin = 0.24;

  final Vector2 _cardSize;
  late final TexturePlaneComponent _outerGlow;
  late final TexturePlaneComponent _highlight;
  late final TexturePlaneComponent _ban;

  ChainFailure? _chainFailure;
  ui.Color? _highlightColor;
  ui.Color? _glowColor;
  double _opacity = 1;

  Vector2 get cardSize => _cardSize;

  set opacity(double value) {
    final v = value.clamp(0.0, 1.0);
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
    _outerGlow.opacity = v;
    _highlight.opacity = v;
    _ban.opacity = v;
  }

  /// 设置整卡描边高亮颜色；null 隐藏卡面发光层。
  void setHighlight(ui.Color? color) {
    if (color == _highlightColor) return;
    _highlightColor = color;
    if (color == null) {
      _highlight.hide();
      return;
    }
    _highlight.tint = color;
    if (!_highlight.visible) {
      _highlight.show(highlightTexture);
    }
  }

  /// 设置外发光颜色；null 隐藏外发光层。
  void setGlow(ui.Color? color) {
    if (color == _glowColor) return;
    _glowColor = color;
    if (color == null) {
      _outerGlow.hide();
      return;
    }
    _outerGlow.tint = color;
    if (!_outerGlow.visible) {
      _outerGlow.show(glowTexture);
    }
  }

  /// 设置连锁失败 BAN 前景图；null 隐藏 BAN 层。
  void setChainFailure(ChainFailure? failure) {
    if (failure == _chainFailure) return;
    _chainFailure = failure;
    if (failure == null) {
      _ban.hide();
      return;
    }
    _ban.show(() => CardForeground.chainBan(failure));
  }

  /// 热重载后重载所有可见前景层贴图。
  void reload() {
    _outerGlow.reload();
    _highlight.reload();
    _ban.reload();
  }

  /// 整卡描边高亮遮罩贴图（纯白，由材质 tint 着色）。
  static Future<ImageTexture> highlightTexture() {
    return CardTextureCache.instance.bakedTexture((
      'foreground',
      'highlight',
    ), () => _imageTexture(_paintHighlight()));
  }

  /// 外发光柔光遮罩贴图（纯白，由材质 tint 着色）。
  static Future<ImageTexture> glowTexture() {
    return CardTextureCache.instance.bakedTexture((
      'foreground',
      'glow',
    ), () => _imageTexture(_paintOuterGlow()));
  }

  /// 连锁失败 BAN 覆盖层贴图（整卡大小）：半透明压暗 + 危险色外框 + 贯穿斜杠 +
  /// 中心封条（禁止符号 + 文案）。
  static Future<ImageTexture> chainBan(ChainFailure failure) {
    return CardTextureCache.instance.bakedTexture((
      'foreground',
      'ban',
      failure,
    ), () => _imageTexture(_paintChainBan(failure)));
  }

  static Future<ImageTexture> _imageTexture(Future<ui.Image> image) async {
    return ImageTexture.create(await image);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await addAll([_outerGlow, _highlight, _ban]);
  }

  static Future<ui.Image> _paintHighlight() async {
    const w = 264.0;
    const h = 384.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final card = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(14),
    );
    // 与 r1 一致：卡面高亮是清晰的整卡描边（柔光由外发光层单独负责）。
    canvas.drawRRect(
      card.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const ui.Color(0xFFFFFFFF),
    );
    return recorder.endRecording().toImage(w.toInt(), h.toInt());
  }

  static Future<ui.Image> _paintOuterGlow() async {
    const cardW = 264.0;
    const cardH = 384.0;
    const margin = 96.0;
    const w = cardW + margin * 2;
    const h = cardH + margin * 2;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final card = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(margin, margin, cardW, cardH),
      const ui.Radius.circular(18),
    );
    // 只在卡体轮廓之外绘制柔光，避免盖染卡面内部；柔光范围与 r1 的
    // blur(12) + inflate 相对卡宽等比放大。
    final cardPath = ui.Path()..addRRect(card);
    final outside = ui.Path.combine(
      ui.PathOperation.difference,
      ui.Path()..addRect(const ui.Rect.fromLTWH(0, 0, w, h)),
      cardPath,
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(
      card.inflate(8),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 16
        ..color = const ui.Color(0xFFFFFFFF)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 26),
    );
    canvas.restore();
    return recorder.endRecording().toImage(w.toInt(), h.toInt());
  }

  static Future<ui.Image> _paintChainBan(ChainFailure failure) async {
    const w = 264.0;
    const h = 384.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = failure == ChainFailure.negated
        ? const ui.Color(0xFFFF3B5C)
        : const ui.Color(0xFFFFB84D);
    final label = failure == ChainFailure.negated ? '发动无效' : '效果无效';
    final card = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(14),
    );
    // 压暗卡面，保留底下卡图可见。
    canvas.drawRRect(card, ui.Paint()..color = const ui.Color(0x99050A12));
    // 斜纹封条质感。
    canvas.save();
    canvas.clipRRect(card);
    final stripe = ui.Paint()
      ..color = accent.withValues(alpha: 0.14)
      ..strokeWidth = 12;
    for (var x = -h; x < w + h; x += 34) {
      canvas.drawLine(ui.Offset(x.toDouble(), h), ui.Offset(x + h, 0), stripe);
    }
    canvas.restore();
    // 危险色外框。
    canvas.drawRRect(
      card.deflate(4),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = accent,
    );
    // 贯穿斜杠（禁用标志）。
    canvas.save();
    canvas.clipRRect(card);
    canvas.drawLine(
      const ui.Offset(12, h - 18),
      const ui.Offset(w - 12, 18),
      ui.Paint()
        ..color = accent.withValues(alpha: 0.8)
        ..strokeWidth = 10
        ..strokeCap = ui.StrokeCap.round,
    );
    canvas.restore();
    // 中心封条带。
    final band = ui.RRect.fromRectAndRadius(
      ui.Rect.fromCenter(
        center: const ui.Offset(w / 2, h / 2),
        width: w - 22,
        height: 108,
      ),
      const ui.Radius.circular(12),
    );
    canvas.drawRRect(band, ui.Paint()..color = const ui.Color(0xE60A0E18));
    canvas.drawRRect(
      band,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = accent,
    );
    // 禁止符号（圆圈 + 斜杠）。
    final icon = ui.Offset(w / 2, h / 2 - 28);
    canvas.drawCircle(
      icon,
      14,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = accent,
    );
    canvas.drawLine(
      icon.translate(-9, -9),
      icon.translate(9, 9),
      ui.Paint()
        ..strokeWidth = 6
        ..strokeCap = ui.StrokeCap.round
        ..color = accent,
    );
    // 文案。
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: 44,
              fontWeight: ui.FontWeight.w900,
              maxLines: 1,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xFFF3F8FF),
              shadows: [ui.Shadow(color: accent, blurRadius: 10)],
            ),
          )
          ..addText(label);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: w - 24));
    canvas.drawParagraph(paragraph, const ui.Offset(12, h / 2 - 2));
    return recorder.endRecording().toImage(w.toInt(), h.toInt());
  }
}
