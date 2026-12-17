import 'dart:ui' as ui;

import 'package:flame_3d/resources.dart';

import 'texture_plane_component.dart';

/// 卡面角标组件（3D 贴图平面 + 纯 Canvas 烘焙缓存）。
///
/// 每个 [CardBadge] 实例对应一枚卡面角标（连锁/提醒/数量/指示物），
/// 继承 [TexturePlaneComponent] 复用 mesh、材质、贴图加载、显隐、透明度
/// 与热重载生命周期；贴图烘焙缓存统一以静态方法提供，供所有卡片共享。
///
/// - 左上角：连锁序列 CL1 / CL2 …（按序号缓存，换序号才重烘）
/// - 右上角：红色圆圈提醒（只烘一次）
/// - 右下角：数量 / 素材数（按数值缓存）
class CardBadge extends TexturePlaneComponent {
  CardBadge({required super.size, required super.position})
    : super.custom(
        material: UnlitMaterial(albedoColor: const ui.Color(0x00000000)),
      );

  /// 连锁角标的世界尺寸（设计上必须明显窄于一张卡）。
  static const double chainW = 0.26;
  static const double chainH = 0.12;

  /// 提醒圆点的世界直径。
  static const double alertSize = 0.11;

  static final Map<(int, bool), Future<ImageTexture>> _chainCache = {};
  static Future<ImageTexture>? _alert;

  /// CL 角标贴图（按序号 + 是否无效缓存）。
  static Future<ImageTexture> chain(int sequence, {bool negated = false}) {
    return _chainCache.putIfAbsent((sequence, negated), () {
      return _imageTexture(_paintChain('CL$sequence', negated: negated));
    });
  }

  /// 红色圆圈提醒贴图（单例）。
  static Future<ImageTexture> alert() {
    return _alert ??= _imageTexture(_paintAlert());
  }

  /// [Picture.toImage] 是异步的（Impeller 下 toImageSync 可能拿到空白图），
  /// 统一走 Flame 的 [ImageTexture.create] 管线。
  static Future<ImageTexture> _imageTexture(Future<ui.Image> image) async {
    return ImageTexture.create(await image);
  }

  /// 右下角数量角标的贴图（按数字缓存）。
  ///
  /// 牌堆/墓地/除外/额外卡组要显示「还剩几张」，额外怪兽区显示「素材几张」。
  /// 数字直接烘进贴图（不用 DigitAtlas 逐字排版），文字更紧凑。
  static const double countW = 0.24;
  static const double countH = 0.14;

  static final Map<int, Future<ImageTexture>> _countCache = {};

  /// 数量角标贴图（按数值缓存）。
  static Future<ImageTexture> count(int value) {
    return _countCache.putIfAbsent(value, () {
      return _imageTexture(_paintCount(value));
    });
  }

  /// 指示物角标贴图（金色，按总数缓存）。
  static const double counterW = 0.24;
  static const double counterH = 0.14;

  static final Map<int, Future<ImageTexture>> _counterCache = {};

  static Future<ImageTexture> counter(int total) {
    return _counterCache.putIfAbsent(total, () {
      return _imageTexture(_paintCounter(total));
    });
  }

  static Future<ui.Image> _paintCounter(int value) async {
    const px = 128;
    const w = px * 2.0;
    const h = 112.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(20),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0xE60A1421));
    canvas.drawRRect(
      rrect.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const ui.Color(0xFFFFC857),
    );

    final text = value > 99 ? '99+' : value.toString();
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: value > 99 ? 56 : 72,
              fontWeight: ui.FontWeight.w700,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xFFFFE6A8),
              shadows: [
                ui.Shadow(color: const ui.Color(0xFFFFC857), blurRadius: 10),
              ],
            ),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
    return recorder.endRecording().toImage(px * 2, 112);
  }

  static Future<ui.Image> _paintCount(int value) async {
    const px = 128;
    const w = px * 2.0;
    const h = 112.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(20),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0xE60A1421));
    canvas.drawRRect(
      rrect.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const ui.Color(0xFF22E6FF),
    );

    final text = value > 99 ? '99+' : value.toString();
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: value > 99 ? 56 : 72,
              fontWeight: ui.FontWeight.w700,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xFFBFF9E6),
              shadows: [
                ui.Shadow(color: const ui.Color(0xFF22E6FF), blurRadius: 10),
              ],
            ),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));

    return recorder.endRecording().toImage(px * 2, 112);
  }

  /// 热重载：清缓存并重烘（下次取用即重画）。
  static void invalidate() {
    _chainCache.clear();
    _alert = null;
    _countCache.clear();
    _counterCache.clear();
  }

  static Future<ui.Image> _paintChain(
    String text, {
    bool negated = false,
  }) async {
    const px = 128;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    const w = px * 2.0;
    const h = px * 1.0;
    final accent = negated
        ? const ui.Color(0xFFFF3B5C)
        : const ui.Color(0xFF22E6FF);

    final rrect = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(18),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0xE60A1626));
    canvas.drawRRect(
      rrect.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = accent,
    );

    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: 74,
              fontWeight: ui.FontWeight.w700,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: negated
                  ? const ui.Color(0xFFFFC7CF)
                  : const ui.Color(0xFFBFF9E6),
              shadows: [ui.Shadow(color: accent, blurRadius: 12)],
            ),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
    if (negated) {
      canvas.drawLine(
        ui.Offset(w * 0.12, h * 0.5),
        ui.Offset(w * 0.88, h * 0.5),
        ui.Paint()
          ..color = accent
          ..strokeWidth = 6,
      );
    }

    return recorder.endRecording().toImage(px * 2, px);
  }

  static Future<ui.Image> _paintAlert() async {
    const size = 96;
    const s = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final center = ui.Offset(s / 2, s / 2);

    // 外圈柔光 + 实心红点 + 高光
    canvas.drawCircle(
      center,
      s * 0.42,
      ui.Paint()
        ..color = const ui.Color(0xFFFF2E88).withValues(alpha: 0.45)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 8),
    );
    canvas.drawCircle(
      center,
      s * 0.30,
      ui.Paint()..color = const ui.Color(0xFFFF2E88),
    );
    canvas.drawCircle(
      center.translate(-s * 0.08, -s * 0.08),
      s * 0.10,
      ui.Paint()..color = const ui.Color(0xFFFFD7E4).withValues(alpha: 0.9),
    );

    return recorder.endRecording().toImage(size, size);
  }
}
