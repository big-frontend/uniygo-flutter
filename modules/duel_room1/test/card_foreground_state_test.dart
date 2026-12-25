import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Anchor;
import 'package:duel_room1/field/components/card/card_back.dart';
import 'package:duel_room1/field/components/card/card_badge.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/card/card_foreground.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<int>> _render(
  int width,
  int height,
  void Function(Canvas canvas) paint, {
  bool whiteBackground = false,
  Offset translate = Offset.zero,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (whiteBackground) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = Colors.white,
    );
  }
  canvas.save();
  canvas.translate(translate.dx, translate.dy);
  paint(canvas);
  canvas.restore();
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List().toList();
}

int _pixel(List<int> rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return (rgba[i] << 24) |
      (rgba[i + 1] << 16) |
      (rgba[i + 2] << 8) |
      rgba[i + 3];
}

bool _hasPixel(
  List<int> rgba,
  bool Function(int r, int g, int b) test, {
  int offset = 0,
}) {
  for (var i = offset; i + 3 < rgba.length; i += 4) {
    if (test(rgba[i], rgba[i + 1], rgba[i + 2])) return true;
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const w = 89.0;
  const h = 125.0;

  test('CardBadge 不绘制选中/描边/置灰状态层', () async {
    final card = CardComponent(code: 14558127, width: w, height: h);
    card
      ..setBorder(color: const Color(0xFFFF0000), width: 4)
      ..selected = true
      ..dimmed = true;
    final rgba = await _render(w.toInt(), h.toInt(), (canvas) {
      CardBadge(owner: card, width: w, height: h).render(canvas);
    }, whiteBackground: true);
    expect(_hasPixel(rgba, (r, g, b) => r > 200 && g < 80 && b < 80), isFalse);
    // 白底且无角标：CardBadge 不应对整卡做任何置灰/描边。
    for (var i = 0; i < rgba.length; i += 4) {
      expect(rgba[i], 255);
      expect(rgba[i + 1], 255);
      expect(rgba[i + 2], 255);
    }
  });

  test('CardForeground 绘制选中的卡面发光描边', () async {
    final card = CardComponent(code: 14558127, width: w, height: h)
      ..selected = true;
    final rgba = await _render(w.toInt(), h.toInt(), (canvas) {
      CardForeground(
        owner: card,
        width: w,
        height: h,
        radius: 5,
      ).render(canvas);
    }, whiteBackground: true);
    expect(_hasPixel(rgba, (r, g, b) => r < 100 && g > 150 && b > 150), isTrue);
  });

  test('CardForeground 绘制自定义描边与置灰层', () async {
    final bordered = CardComponent(code: 14558127, width: w, height: h)
      ..setBorder(color: const Color(0xFFFF0000), width: 4);
    final borderRgba = await _render(w.toInt(), h.toInt(), (canvas) {
      CardForeground(
        owner: bordered,
        width: w,
        height: h,
        radius: 5,
      ).render(canvas);
    }, whiteBackground: true);
    expect(
      _hasPixel(borderRgba, (r, g, b) => r > 200 && g < 80 && b < 80),
      isTrue,
    );

    final dimmed = CardComponent(code: 14558127, width: w, height: h)
      ..dimmed = true;
    final dimRgba = await _render(w.toInt(), h.toInt(), (canvas) {
      CardForeground(
        owner: dimmed,
        width: w,
        height: h,
        radius: 5,
      ).render(canvas);
    }, whiteBackground: true);
    final center = _pixel(dimRgba, w.toInt(), 44, 62);
    final r = (center >> 24) & 0xFF;
    final g = (center >> 16) & 0xFF;
    final b = (center >> 8) & 0xFF;
    expect(r, lessThan(160));
    expect(g, lessThan(160));
    expect(b, lessThan(160));
  });

  test('CardForeground 绘制外发光且不盖染卡面内部', () async {
    final card = CardComponent(code: 14558127, width: w, height: h)
      ..glowColor = const Color(0xFF00F0FF);
    const translate = Offset(30, 30);
    final rgba = await _render(150, 190, (canvas) {
      CardForeground(
        owner: card,
        width: w,
        height: h,
        radius: 5,
      ).render(canvas);
    }, translate: translate);
    bool hasAlpha(int x, int y) => (rgba[(y * 150 + x) * 4 + 3]) > 0;
    // 卡片左边界 x=30，外发光应落到卡片轮廓之外。
    expect(hasAlpha(28, 60), isTrue);
    // 卡面内部不应被外发光染色。
    expect(hasAlpha(60, 60), isFalse);
  });

  test('CardBack 不再绘制外发光', () async {
    final card = CardComponent(code: 14558127, width: w, height: h)
      ..glowColor = const Color(0xFF00F0FF);
    final rgba = await _render(150, 190, (canvas) {
      CardBack(owner: card, width: w, height: h, radius: 5).render(canvas);
    }, translate: const Offset(30, 30));
    for (var i = 3; i < rgba.length; i += 4) {
      expect(rgba[i], 0);
    }
  });

  test('renderOuterGlow(worldTransform:) 按卡体位姿绘制而非原点', () async {
    final card = CardComponent(
      code: 14558127,
      width: w,
      height: h,
    )..glowColor = const Color(0xFFFF00FF);
    card.anchor = Anchor.center;
    card.position.setValues(365, 300);
    card.angle = 0.5236;
    card.scale.setValues(1.8, 1.8);
    const width = 640;
    const height = 420;
    final rgba = await _render(width, height, (canvas) {
      card.renderOuterGlow(canvas, worldTransform: card.transform);
    });
    bool anyAlpha(int x0, int y0, int x1, int y1) {
      for (var y = math.max(0, y0); y < math.min(height, y1); y++) {
        for (var x = math.max(0, x0); x < math.min(width, x1); x++) {
          if (rgba[(y * width + x) * 4 + 3] > 0) return true;
        }
      }
      return false;
    }

    // 旧实现把发光画在画布原点（局部中心 = 原点）附近，这里应完全没有像素。
    expect(anyAlpha(0, 0, 96, 96), isFalse,
        reason: '原点附近不应有柔光（旧实现未应用卡体位姿）');

    // 卡体局部坐标（以中心为原点）经 worldTransform 映射到画布。
    final m = card.transform.transformMatrix.storage;
    Offset world(double lx, double ly) =>
        Offset(m[0] * lx + m[4] * ly + m[12], m[1] * lx + m[5] * ly + m[13]);
    bool near(Offset p, {int r = 3}) => anyAlpha(
        p.dx.round() - r, p.dy.round() - r, p.dx.round() + r + 1, p.dy.round() + r + 1);

    // 卡心与卡体内部不能被柔光盖染。
    expect(near(world(0, 0)), isFalse, reason: '卡心不应被外发光染色');
    expect(near(world(0, -h / 2 + 12), r: 2), isFalse, reason: '上边缘内侧不应有发光');
    expect(near(world(0, h / 2 - 12), r: 2), isFalse, reason: '下边缘内侧不应有发光');

    // 旋转 30°、放大 1.8 倍后：四条边的外侧紧邻处必须落到实际位姿处的柔光上，
    // 而不是原点（旧实现）。
    expect(near(world(0, -h / 2 - 6)), isTrue, reason: '上边缘外侧应有发光');
    expect(near(world(0, h / 2 + 6)), isTrue, reason: '下边缘外侧应有发光');
    expect(near(world(w / 2 + 6, 0)), isTrue, reason: '右边缘外侧应有发光');
    expect(near(world(-w / 2 - 6, 0)), isTrue, reason: '左边缘外侧应有发光');
  });

  test('隐藏卡（isVisible=false）不绘制柔光', () async {
    final card = CardComponent(
      code: 14558127,
      width: w,
      height: h,
      anchor: Anchor.center,
    )
      ..glowColor = const Color(0xFFFF00FF)
      ..isVisible = false;
    card.position.setValues(160, 120);
    final rgba = await _render(320, 240, (canvas) {
      card.renderOuterGlow(canvas, worldTransform: card.transform);
    });
    for (var i = 3; i < rgba.length; i += 4) {
      expect(rgba[i], 0);
    }
  });
}
