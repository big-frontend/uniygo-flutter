import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';

import '../../util/card_back_art.dart';

/// Flame 侧的卡背 Sprite 缓存。
///
/// 卡背的几何/配色收在 [CardBackArt]（与 Widget 侧共用），这里只做
/// 「同步烘焙一次、全局复用」：卡背是静态图案，每帧重画渐变更占 GPU，
/// 烘成 [Sprite] 后按卡体尺寸缩放绘制即可。
class CardPaint {
  CardPaint._();

  /// 卡背烘焙分辨率（2x，Retina 下不糊）。
  static const double _backW = 128;
  static const double _backH = 180;

  static Sprite? _cardBackSprite;

  /// 卡背 Sprite（同步烘焙一次，全局复用）。圆角已烘进图像
  /// （角部透明），直接按卡体矩形缩放绘制即为圆角卡背。
  ///
  /// 同步（toImageSync）的原因：卡组件在首帧就要画出卡背，等不得异步。
  static Sprite cardBackSprite() {
    final cached = _cardBackSprite;
    if (cached != null) return cached;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    CardBackArt.paint(
      canvas,
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _backW, _backH),
        const Radius.circular(10),
      ),
    );
    final image = recorder.endRecording().toImageSync(
      _backW.toInt(),
      _backH.toInt(),
    );
    return _cardBackSprite = Sprite(image);
  }
}
