import 'dart:ui' as ui;

import 'package:flame_3d/resources.dart';
import 'package:biz/components/card_image3d.dart';

import 'texture_plane_component.dart';
import 'marker_painter.dart';

/// 卡面角标组件（3D 贴图平面 + 纯 Canvas 烘焙）。
///
/// 一枚角标对应一张共享贴图，由 CardComponent 根据当前状态控制显隐。
/// 卡面横置或翻面时，角标保持牌桌正向，锚点不随表示形式移动。
///
/// - 左上角显示连锁序号，下方显示表侧卡的灵摆刻度。
/// - 右上角显示表侧怪兽的星级、超量阶级或连接值，警示红点在同一角上层叠加。
/// - 底部居中显示攻守与升降箭头，左下角为指示物总数，右下角为素材数。
/// - 牌堆剩余张数由 PileComponent 绘制。主阶段指令可点亮有可用动作的
///   墓地、除外区和额外卡组，R3 还会标记可发动效果的场上卡。
///
/// 连锁失败遮罩与描边由 CardForeground 绘制。
class CardBadge extends TexturePlaneComponent {
  CardBadge({required super.size, required super.position})
    : super.custom(
        material: UnlitMaterial(albedoColor: const ui.Color(0x00000000)),
      );

  /// 局部 +Y 朝向观察者。先绘制常驻数值，再绘制状态，最后叠加提醒。
  static const double infoY = .004;
  static const double statusY = .008;
  static const double alertY = .010;

  /// 连锁角标的世界尺寸（设计上必须明显窄于一张卡）。
  static const double chainW = 0.155;
  static const double chainH = chainW;

  /// 提醒圆点的世界直径。
  static const double alertSize = 0.125;

  /// 表侧怪兽 ATK/DEF 角标的世界尺寸。
  static const double statsW = 0.82;
  static const double statsH = 0.20;

  /// 纯数字连锁序号。
  static Future<ImageTexture> chain(int sequence, {bool negated = false}) {
    return CardTextureCache.instance.bakedTexture(
      ('badge', 'chain', sequence, negated),
      () => _imageTexture(
        _paintMarker(MarkerPainter.chain(sequence, negated: negated)),
      ),
    );
  }

  /// 红色圆圈提醒贴图。
  static Future<ImageTexture> alert() {
    return CardTextureCache.instance.bakedTexture((
      'badge',
      'alert',
    ), () => _imageTexture(_paintMarker(const MarkerPainter.alert())));
  }

  static String? scaleLabel(int? left, int? right) =>
      (left ?? 0) > 0 && (right ?? 0) > 0 ? '$left/$right' : null;

  static String? kindLabel({int? level, int? rank, int? link}) {
    if ((rank ?? 0) > 0) return '阶$rank';
    if ((link ?? 0) > 0) return 'LINK$link';
    if ((level ?? 0) > 0) return '★$level';
    return null;
  }

  static Future<ImageTexture> kind(String text) =>
      CardTextureCache.instance.bakedTexture(
        ('badge', 'kind', text),
        () => _imageTexture(
          _paintLabel(
            text,
            text.startsWith('阶')
                ? const ui.Color(0xFFC3B0FF)
                : text.startsWith('LINK')
                ? const ui.Color(0xFF37E2FF)
                : const ui.Color(0xFFFFD56A),
            w: 248,
          ),
        ),
      );

  static String statsLabel({
    int? attack,
    int? defense,
    int? baseAttack,
    int? baseDefense,
  }) {
    String value(int? current, int? base) {
      if (current == null) return '?';
      if (base == null || current == base) return '$current';
      return current > base ? '$current↑' : '$current↓';
    }

    return '${value(attack, baseAttack)}/${value(defense, baseDefense)}';
  }

  static Future<ImageTexture> stats({
    int? baseAttack,
    int? baseDefense,
    required int? attack,
    required int? defense,
    required bool defensePosition,
  }) {
    final text = statsLabel(
      attack: attack,
      defense: defense,
      baseAttack: baseAttack,
      baseDefense: baseDefense,
    );
    return statsTexture(text, defensePosition);
  }

  static Future<ImageTexture> statsTexture(String text, bool defensePosition) {
    return CardTextureCache.instance.bakedTexture(
      ('badge', 'stats', text, defensePosition),
      () => _imageTexture(
        _paintLabel(
          text,
          defensePosition
              ? const ui.Color(0xFF00F0FF)
              : const ui.Color(0xFFFF6193),
        ),
      ),
    );
  }

  static Future<ImageTexture> scales(String text) =>
      CardTextureCache.instance.bakedTexture(
        ('badge', 'scales', text),
        () => _imageTexture(
          _paintLabel(text, const ui.Color(0xFF73FFE3), w: 200),
        ),
      );

  static Future<ui.Image> _paintLabel(
    String text,
    ui.Color accent, {
    double w = 448,
  }) async {
    const h = 112.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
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
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: 68,
              fontWeight: ui.FontWeight.w900,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(ui.TextStyle(color: accent))
          ..addText(text);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: 2048));
    // 长数值与升降箭头保持在同一行，按实际字宽缩放，避免截断 DEF。
    final scale = ((w - 24) / paragraph.longestLine).clamp(0.0, 1.0);
    canvas.translate(w / 2, h / 2);
    canvas.scale(scale, 1);
    canvas.drawParagraph(
      paragraph,
      ui.Offset(-paragraph.width / 2, -paragraph.height / 2),
    );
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

  static Future<ui.Image> _paintMarker(MarkerPainter painter) {
    final recorder = ui.PictureRecorder();
    painter.paint(ui.Canvas(recorder), const ui.Size.square(128));
    return recorder.endRecording().toImage(128, 128);
  }
}
