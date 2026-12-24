import 'dart:async' as async;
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

  int _code = 0;
  bool _faceDown = false;
  bool _bodyVisible = true;
  bool _rotated = false;
  bool _disposed = false;
  ui.Image? _image;
  bool _imageRequested = false;
  int _requestSerial = 0;
  async.Timer? _retryTimer;
  int _retryAttempt = 0;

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
      _cancelRetry();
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
      _cancelRetry();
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
    // Flame 在 onMount 返回后才设置 isMounted，首帧也要加载已分配的手牌。
    _requestImage(mounting: true);
  }

  @override
  void onRemove() {
    _disposed = true;
    _imageRequested = false;
    _requestSerial++;
    _cancelRetry();
    _disposeImage();
    super.onRemove();
  }

  void _requestImage({bool mounting = false}) {
    if (_disposed ||
        (!mounting && !isMounted) ||
        !_faceVisible ||
        _imageRequested) {
      return;
    }
    if (_image != null) return;
    // 预热/已解码的卡图同步上屏：首帧就画卡面，不再先露占位块。
    final cached = CardImageLoader.I.peek(_code, targetWidth: decodeWidth);
    if (cached != null) {
      _imageRequested = false;
      _retryAttempt = 0;
      _disposeImage();
      _image = cached;
      return;
    }
    if (!asyncFaceLoad) return;
    // 卡面 URL 无效/未配置：确定性失败，不重试。
    if (CardImageLoader.I.urlsFor(_code).isEmpty) return;
    _imageRequested = true;
    _retryAttempt = 0;
    final serial = ++_requestSerial;
    final requestedCode = _code;
    async.unawaited(_loadOnce(requestedCode, serial));
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  bool _isStale(int serial, int requestedCode) =>
      _disposed ||
      serial != _requestSerial ||
      _code != requestedCode ||
      _faceDown ||
      !_bodyVisible;

  /// r1 2D 卡面与 r3 3D 卡面同样会碰到瞬时加载失败：原先 image == null
  /// 只清 _imageRequested 就结束，卡面永远停在占位块，除非正好触发
  /// setFace/bodyVisible/重新挂载再来一次。这里按统一节奏退避重试。
  Future<void> _loadOnce(int requestedCode, int serial) async {
    ui.Image? image;
    try {
      image = await CardImageLoader.I.load(
        requestedCode,
        targetWidth: decodeWidth,
      );
    } catch (_) {
      image = null;
    }
    if (_isStale(serial, requestedCode)) {
      image?.dispose();
      return;
    }
    if (image != null) {
      _imageRequested = false;
      _retryAttempt = 0;
      _disposeImage();
      _image = image;
      return;
    }
    final delays = CardImageLoader.retryDelays;
    if (_retryAttempt >= delays.length) {
      // 重试次数用完：解锁，下次 setFace/bodyVisible/挂载可再发起。
      _imageRequested = false;
      return;
    }
    final delay = delays[_retryAttempt++];
    _cancelRetry();
    _retryTimer = async.Timer(delay, () {
      _retryTimer = null;
      if (_isStale(serial, requestedCode)) return;
      async.unawaited(_loadOnce(requestedCode, serial));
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
    } else {
      // 可见卡加载中显示 code 占位图；不使用卡背兜底（里侧卡由 CardBack 负责）。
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
