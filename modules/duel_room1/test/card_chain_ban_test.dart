import 'dart:ui' as ui;

import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room1/field/components/card/card_badge.dart';
import 'package:duel_room1/field/components/card/card_component.dart';
import 'package:duel_room1/field/components/card/card_foreground.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<int>> _renderCardFace(
  ChainFailure? failure, {
  bool useForeground = true,
  bool destroyed = false,
}) async {
  const w = 89.0;
  const h = 125.0;
  final card = CardComponent(code: 14558127, width: w, height: h);
  card.chainSequence = 2;
  card.chainFailure = failure;
  card.chainDestroyed = destroyed;
  final layer = useForeground
      ? CardForeground(owner: card, width: w, height: h, radius: 5)
      : CardBadge(owner: card, width: w, height: h);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFF0A1018),
  );
  layer.render(canvas);
  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List().toList();
}

bool _hasPixel(List<int> rgba, bool Function(int r, int g, int b) test) {
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (test(rgba[i], rgba[i + 1], rgba[i + 2])) return true;
  }
  return false;
}

/// 覆盖层必须铺满整张卡：右缘与下缘都要能找到强调色像素（之前坐标按
/// 「以卡心为原点」画，只有左上那一半能着墨）。
bool _coversCardEdges(List<int> rgba, bool Function(int r, int g, int b) test) {
  const w = 89;
  const h = 125;
  var rightEdge = false;
  var bottomEdge = false;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (!test(rgba[i], rgba[i + 1], rgba[i + 2])) continue;
      if (x >= w - 6) rightEdge = true;
      if (y >= h - 6) bottomEdge = true;
    }
  }
  return rightEdge && bottomEdge;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('CardBadge 不再绘制连锁失败 BAN 前景图', () async {
    final rgba = await _renderCardFace(
      ChainFailure.negated,
      useForeground: false,
    );
    expect(
      _hasPixel(rgba, (r, g, b) => r > 220 && g < 100 && b < 130),
      isFalse,
    );
  });

  test('无失败时卡面不画 BAN 覆盖层', () async {
    final rgba = await _renderCardFace(null);
    expect(
      _hasPixel(rgba, (r, g, b) => r > 220 && g < 100 && b < 130),
      isFalse,
    );
  });

  test('发动被无效：卡面画红色 BAN 覆盖层并铺满整卡', () async {
    final rgba = await _renderCardFace(ChainFailure.negated);
    bool red(int r, int g, int b) => r > 220 && g < 100 && b < 130;
    expect(_hasPixel(rgba, red), isTrue);
    expect(_coversCardEdges(rgba, red), isTrue);
  });

  test('效果被无效：卡面画琥珀色 BAN 覆盖层并铺满整卡', () async {
    final rgba = await _renderCardFace(ChainFailure.disabled);
    bool amber(int r, int g, int b) => r > 220 && g > 150 && g < 210 && b < 120;
    expect(_hasPixel(rgba, amber), isTrue);
    expect(_coversCardEdges(rgba, amber), isTrue);
  });

  test('无效后被破坏：改用珊瑚色裂纹破坏覆盖层并铺满整卡', () async {
    final rgba = await _renderCardFace(
      ChainFailure.disabled,
      destroyed: true,
    );
    bool coral(int r, int g, int b) => r > 220 && g > 90 && g < 165 && b < 120;
    expect(_hasPixel(rgba, coral), isTrue);
    expect(_coversCardEdges(rgba, coral), isTrue);
  });

  test('没有连锁失败但被破坏：同样画裂纹破坏覆盖层', () async {
    final rgba = await _renderCardFace(null, destroyed: true);
    bool coral(int r, int g, int b) => r > 220 && g > 90 && g < 165 && b < 120;
    expect(_hasPixel(rgba, coral), isTrue);
    expect(_coversCardEdges(rgba, coral), isTrue);
  });
}
