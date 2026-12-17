import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import '../card_image_loader.dart';

/// 2D 卡面图片组件（Flame [Component]）。
///
/// 负责一张表侧卡面的：
/// - 通过 [CardImageLoader] 加载/缓存卡图（cached_network_image +
///   flutter_cache_manager + Flutter ImageCache）；
/// - 持有组件自有的 `ui.Image` 克隆，换卡/移除时释放；
/// - 在自身 render 中圆角裁剪并绘制卡面、占位块或降级卡背。
///
/// 卡背、卡组顶牌背、ATK/DEF/连锁/提醒/数量角标由房间的 CardComponent
/// 负责；本组件只做可跨房间复用的“图片层”。
class CardImage extends Component {
  CardImage({
    required this.width,
    required this.height,
    this.radius = 5,
    this.asyncFaceLoad = true,
    this.decodeWidth = 256,
    int code = 0,
    bool faceDown = false,
    this.fallbackPainter,
  }) {
    _code = code;
    _faceDown = faceDown;
  }

  final double width;
  final double height;
  final double radius;

  /// 飞行卡等瞬时卡可关闭异步网络加载，仅查已缓存图片。
  final bool asyncFaceLoad;

  /// 请求解码宽度（只影响内存解码尺寸，不改变磁盘缓存）。
  final int? decodeWidth;

  /// 表侧但图片未命中且 [asyncFaceLoad] 为 false 时的绘制回调
  /// （r1 用它画普通卡背，避免飞行卡停在占位块）。
  final void Function(Canvas canvas, Rect rect, RRect rrect)? fallbackPainter;

  int _code = 0;
  bool _faceDown = false;
  bool _bodyVisible = true;
  bool _rotated = false;
  bool _disposed = false;
  ui.Image? _image;
  bool _imageRequested = false;
  int _requestSerial = 0;

  int get code => _code;
  bool get faceDown => _faceDown;
  bool get bodyVisible => _bodyVisible;
  bool get rotated => _rotated;
  bool get hasImage => _image != null;
  bool get _faceVisible => _bodyVisible && !_faceDown && _code > 0;

  set bodyVisible(bool value) {
    if (_bodyVisible == value) return;
    _bodyVisible = value;
    if (value) {
      _requestImage();
    } else {
      _requestSerial++;
      _disposeImage();
      _imageRequested = false;
    }
  }

  set rotated(bool value) {
    if (_rotated == value) return;
    _rotated = value;
  }

  /// 卡号 + 是否里侧；变化才释放旧图并重新请求。
  void setFace({required int code, required bool faceDown}) {
    if (code == _code && faceDown == _faceDown) {
      _requestImage();
      return;
    }
    final faceChanged = code != _code || faceDown != _faceDown;
    _code = code;
    _faceDown = faceDown;
    if (faceChanged) {
      _requestSerial++;
      _disposeImage();
      _imageRequested = false;
    }
    _requestImage();
  }

  void _disposeImage() {
    _image?.dispose();
    _image = null;
  }

  @override
  void onMount() {
    super.onMount();
    _disposed = false;
    _imageRequested = false;
    _requestImage();
  }

  @override
  void onRemove() {
    _disposed = true;
    _imageRequested = false;
    _requestSerial++;
    _disposeImage();
    super.onRemove();
  }

  void _requestImage() {
    if (_disposed || !isMounted || !_faceVisible || _imageRequested) return;
    if (_image != null) return;
    if (!asyncFaceLoad) return;
    _imageRequested = true;
    final serial = ++_requestSerial;
    final requestedCode = _code;
    CardImageLoader.I.load(requestedCode, targetWidth: decodeWidth).then((
      image,
    ) {
      if (_disposed ||
          serial != _requestSerial ||
          _code != requestedCode ||
          _faceDown ||
          !_bodyVisible) {
        image?.dispose();
        return;
      }
      if (image == null) {
        _imageRequested = false;
        return;
      }
      _imageRequested = false;
      _disposeImage();
      _image = image;
    });
  }

  @override
  void render(Canvas canvas) {
    if (!_bodyVisible || _faceDown || _code <= 0) return;
    canvas.save();
    canvas.translate(width / 2, height / 2);
    if (_rotated) {
      canvas.rotate(math.pi / 2);
      canvas.scale(0.74, 0.74);
    }
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: width,
      height: height,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    final image = _image;
    if (image != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      _imagePaint.color = Colors.white;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        rect,
        _imagePaint,
      );
      canvas.restore();
      canvas.drawRRect(rrect, _faceBorderPaint);
    } else if (!asyncFaceLoad && fallbackPainter != null) {
      canvas.save();
      canvas.clipRRect(rrect);
      fallbackPainter!(canvas, rect, rrect);
      canvas.restore();
    } else {
      canvas.drawRRect(rrect, _placeholderPaint);
      _codePaint.render(
        canvas,
        '$_code',
        Vector2.zero(),
        anchor: Anchor.center,
      );
    }
    canvas.restore();
  }

  static final _imagePaint = Paint();
  static final _faceBorderPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _placeholderPaint = Paint()..color = Colors.brown.shade300;
  static final _codePaint = TextPaint(
    style: const TextStyle(
      color: Colors.white54,
      fontSize: 8,
      fontFamily: 'Orbitron',
    ),
  );
}
