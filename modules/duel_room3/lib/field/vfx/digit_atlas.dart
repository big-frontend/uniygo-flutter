import 'dart:ui' as ui;

import 'package:flame_3d/resources.dart';
import 'package:flutter/foundation.dart';

/// 字形纹理：Canvas 烘焙 0-9 / + / - / C / L 共 14 个字形（池化复用）。
///
/// flame_3d 无文本渲染，数字（以及连锁标记 `CL` 前缀）= 贴字形的 billboard 平面。
class DigitAtlas {
  DigitAtlas._();
  static final DigitAtlas instance = DigitAtlas._();

  final Map<String, ImageTexture> _glyphs = {};
  Future<void>? _baking;

  /// 全部烘焙字符（顺序即烘焙顺序）。
  ///
  /// `C` / `L` 供连锁顺序标记 `CL1` / `CL2` … 使用（设计稿
  /// `03 动效时间轴` 第 06 行），字号与数字一致，不单独调参。
  @visibleForTesting
  static const List<String> chars = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '+',
    '-',
    'C',
    'L',
  ];

  /// 烘焙全部字形（幂等）。
  Future<void> ensureBaked() {
    return _baking ??= () async {
      for (final ch in chars) {
        _glyphs[ch] = await ImageTexture.create(await _bakeGlyph(ch));
      }
    }();
  }

  ImageTexture? glyph(String ch) => _glyphs[ch];

  /// Flutter 热重载：丢掉已烘焙的字形，下次 [ensureBaked] 用新代码重烘。
  ///
  /// 只清字形表、不动使用方的材质引用：已经上屏的数字继续用旧字形，
  /// 热重载之后新建的（伤害数字 / 连锁徽标）拿到的是新字形。
  void invalidate() {
    _glyphs.clear();
    _baking = null;
  }

  static Future<ui.Image> _bakeGlyph(
    String ch, {
    int w = 64,
    int h = 88,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center))
          ..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xFFFFFFFF),
              fontSize: 72,
              fontWeight: ui.FontWeight.w900,
              // 描边效果：阴影叠两层
              shadows: const [
                ui.Shadow(color: ui.Color(0xFF000000), blurRadius: 4),
                ui.Shadow(
                  color: ui.Color(0xFF000000),
                  blurRadius: 1,
                  offset: ui.Offset(2, 2),
                ),
              ],
            ),
          )
          ..addText(ch);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: w.toDouble()));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
    return recorder.endRecording().toImage(w, h);
  }
}
