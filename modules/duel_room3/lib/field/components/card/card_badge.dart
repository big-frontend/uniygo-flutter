import 'dart:ui' as ui;

import 'package:flame_3d/resources.dart';
import 'package:biz/components/card_image3d.dart';

import 'texture_plane_component.dart';

/// 卡面角标组件（3D 贴图平面 + 纯 Canvas 烘焙）。
///
/// 每个 [CardBadge] 实例对应一枚卡面角标（连锁/提醒/数量/指示物）；
/// 整卡范围的前景图（如连锁失败 BAN）由 `CardForeground` 负责。
/// 继承 [TexturePlaneComponent] 复用 mesh、材质、贴图加载、显隐、透明度
/// 与热重载生命周期；贴图通过 CardTextureCache 按 key 跨卡共享，
/// reload 时重新取用（热重载清烘焙缓存后按新代码重烘）。
///
/// - 左上角：连锁序列 CL1 / CL2 …
/// - 右上角：红色圆圈提醒
/// - 右下角：数量 / 素材数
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

  /// 表侧怪兽 ATK/DEF 角标的世界尺寸。
  static const double statsW = 0.82;
  static const double statsH = 0.20;

  /// CL 角标贴图。
  static Future<ImageTexture> chain(int sequence, {bool negated = false}) {
    return CardTextureCache.instance.bakedTexture((
      'badge',
      'chain',
      sequence,
      negated,
    ), () => _imageTexture(_paintChain('CL$sequence', negated: negated)));
  }

  /// 红色圆圈提醒贴图。
  static Future<ImageTexture> alert() {
    return CardTextureCache.instance.bakedTexture((
      'badge',
      'alert',
    ), () => _imageTexture(_paintAlert()));
  }

  /// 表侧怪兽 ATK/DEF 角标贴图；守备显示 DEF，攻击显示 ATK。
  static Future<ImageTexture> stats({
    int? level,
    required int? attack,
    required int? defense,
    required bool defensePosition,
  }) {
    return CardTextureCache.instance.bakedTexture(
      ('badge', 'stats', level, attack, defense, defensePosition),
      () => _imageTexture(
        _paintStats(
          'ATK / DEF',
          null,
          defensePosition,
          both:
              '${level == null ? "" : "★$level  "}${attack ?? "?"} / ${defense ?? "?"}',
        ),
      ),
    );
  }

  static Future<ui.Image> _paintStats(
    String label,
    int? value,
    bool defensePosition, {
    String? both,
  }) async {
    const w = 320.0;
    const h = 112.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = defensePosition
        ? const ui.Color(0xFF00F0FF)
        : const ui.Color(0xFFFF6193);
    final rrect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, w, h),
      const ui.Radius.circular(18),
    );
    canvas.drawRRect(rrect, ui.Paint()..color = const ui.Color(0xD90A101A));
    canvas.drawRRect(
      rrect.deflate(3),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = accent.withValues(alpha: 0.8),
    );
    final text = both ?? (value == null ? label : '$label $value');
    final fontSize = text.length <= 7 ? 52.0 : 44.0;
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: fontSize,
              fontWeight: ui.FontWeight.w900,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(ui.TextStyle(color: accent))
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
    return recorder.endRecording().toImage(w.toInt(), h.toInt());
  }

  /// [Picture.toImage] 是异步的（Impeller 下 toImageSync 可能拿到空白图），
  /// 统一走 Flame 的 [ImageTexture.create] 管线。
  static Future<ImageTexture> _imageTexture(Future<ui.Image> image) async {
    return ImageTexture.create(await image);
  }

  /// 右下角数量角标的贴图。
  ///
  /// 牌堆/墓地/除外/额外卡组要显示「还剩几张」，额外怪兽区显示「素材几张」。
  /// 数字直接烘进贴图（不用 DigitAtlas 逐字排版），文字更紧凑。
  static const double countW = 0.24;
  static const double countH = 0.14;

  /// 数量角标贴图。
  static Future<ImageTexture> count(int value) {
    return CardTextureCache.instance.bakedTexture((
      'badge',
      'count',
      value,
    ), () => _imageTexture(_paintCount(value)));
  }

  /// 指示物角标贴图（金色）。
  static const double counterW = 0.24;
  static const double counterH = 0.14;

  static Future<ImageTexture> counter(int total) {
    return CardTextureCache.instance.bakedTexture((
      'badge',
      'counter',
      total,
    ), () => _imageTexture(_paintCounter(total)));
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
