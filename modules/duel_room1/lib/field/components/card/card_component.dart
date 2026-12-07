import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/text.dart';
import 'package:flutter/material.dart';

import '../../duel_field_game.dart';
import 'card_paint.dart';

/// 单张卡的**纯 UI**：只回答「这张卡画成什么样」。
///
/// 状态一律由外部判断后传入；卡片自己不做任何游戏逻辑判断：
/// 1. 卡面渲染（表侧取卡图，里侧/未知取卡背，卡组顶卡取卡组背）；
/// 2. 守备表示时整张卡横置 90°（沿用场地卡槽既有的 0.74 缩放）；
/// 3. 表侧怪兽右上角 ATK/DEF 角标；
/// 4. 左上角连锁序列徽标（序号消失后停留 1s 再淡出 0.3s）；
/// 5. 右上角提示红点、右下角数量角标，以及可选的描边/置灰/外发光
///    （手牌激活态的底层光晕也由这里画，保证发光与卡体同一变换）；
/// 6. 可选的主点击 / hover / 右键监听（与 CardWidget 同一职责边界：
///    卡只回答「我有没有被点到/悬浮」，选卡/检视/放置等语义由注入方闭包
///    决定）。
///
/// 位置、生命周期、UI 状态决策**不在这里**——那些属于场上卡层
/// （ZoneGridComponent）、手牌栏（HandBarComponent）与飞牌动画；
/// 卡槽（[CardSlotComponent]）只负责挂载与 hover 缩放。
/// 场上卡、手牌、飞牌共用这一个组件：差别只有尺寸、朝向与状态，
/// 渲染逻辑只维护这一份。
class CardComponent extends PositionComponent
    with
        HasGameReference<DuelFieldGame>,
        HasVisibility,
        TapCallbacks,
        HoverCallbacks,
        SecondaryTapCallbacks
    implements OpacityProvider {
  factory CardComponent({
    int code = 0,
    bool faceDown = false,
    bool deckTop = false,
    double width = DuelFieldLayout.slotWidth - 2,
    double height = DuelFieldLayout.slotHeight - 2,
    double radius = 5,
    Anchor anchor = Anchor.topLeft,
    bool asyncFaceLoad = true,
  }) {
    return CardComponent._(
      code,
      faceDown,
      deckTop,
      radius,
      asyncFaceLoad,
      Vector2(width, height),
      anchor,
    );
  }

  CardComponent._(
    this._code,
    this._faceDown,
    this._deckTop,
    this._radius,
    this._asyncFaceLoad,
    Vector2 size,
    Anchor anchor,
  ) : super(size: size, anchor: anchor);

  // ───────────────────────── 静态绘制资源 ─────────────────────────

  static final _imagePaint = Paint();
  static final _faceBorderPaint = Paint()
    ..color = Colors.white.withValues(alpha: 0.7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _placeholderPaint = Paint()..color = Colors.brown.shade300;

  static final _codePaint = TextPaint(
    style: TextStyle(
      color: Colors.white54,
      fontSize: 8,
      fontFamily: 'Orbitron',
    ),
  );
  static final _atkTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFF6193),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );
  static final _defTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFF00F0FF),
      fontSize: 8,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
    ),
  );

  static final _badgeBgPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.82);
  static final _atkBadgeBorderPaint = Paint()
    ..color = const Color(0xFFFF6193).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final _defBadgeBorderPaint = Paint()
    ..color = const Color(0xFF00F0FF).withValues(alpha: 0.62)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;

  static final _chainFillPaint = Paint()..color = const Color(0xD90A101A);
  static final _chainBorderPaint = Paint()
    ..color = const Color(0xFFFFD700)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  static final _chainGlowPaint = Paint()
    ..color = const Color(0x59FFD700)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _chainTextPaint = TextPaint(
    style: const TextStyle(
      color: Color(0xFFFFD700),
      fontSize: 12,
      fontWeight: FontWeight.w900,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );

  static final _alertBorderPaint = Paint()..color = const Color(0xE6080D12);
  static final _alertDotPaint = Paint()..color = const Color(0xFFFF5252);

  static final _countBadgePaint = Paint()..color = const Color(0xD90A101A);
  static final _countTextPaint = TextPaint(
    style: const TextStyle(
      color: Colors.white,
      fontSize: 9,
      fontWeight: FontWeight.w800,
      fontFamily: 'Orbitron',
      height: 1,
    ),
  );

  static final _dimPaint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55);

  static final _glowPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

  static final _deckBackGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: const [Color(0xFF071018), Color(0xFF15314E), Color(0xFF050910)],
    stops: const [0.0, 0.52, 1.0],
  );
  static final _deckStripePaint = Paint()
    ..color = const Color(0x2800F0FF)
    ..strokeWidth = 2.0;
  static final _deckRingPaint = Paint()
    ..color = const Color(0x6600F0FF)
    ..style = PaintingStyle.stroke;
  static final _deckDiamondFillPaint = Paint()..color = const Color(0x2200F0FF);
  static final _deckDiamondStrokePaint = Paint()
    ..color = const Color(0xAA9AEFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  static final _deckBorderPaint = Paint()
    ..color = const Color(0xAA9AEFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.1;

  static const _selectRingColor = Color(0xFF00F0FF);

  // ───────────────────────── 卡面 ─────────────────────────

  int _code;
  bool _faceDown;
  bool _deckTop;
  final double _radius;

  /// 飞行卡只查缓存：转瞬即逝，等网络不如先画卡背。
  final bool _asyncFaceLoad;

  ui.Image? _image;
  bool _imageRequested = false;
  bool _disposed = false;

  int get code => _code;
  bool get faceDown => _faceDown;
  bool get deckTop => _deckTop;

  bool _bodyVisible = true;

  /// 卡图/卡背是否绘制（空槽位只画槽位底与角标时为 false）。
  bool get bodyVisible => _bodyVisible;

  /// 显示/隐藏卡体；隐藏时释放卡图克隆（空槽位不占 GPU 内存）。
  void setBodyVisible(bool value) {
    if (value == _bodyVisible) return;
    _bodyVisible = value;
    if (value) {
      _requestImage();
    } else {
      _disposeImage();
      _imageRequested = false;
    }
  }

  /// 卡号 + 表示形式 + 是否卡组顶卡；变化才重取卡图。
  void setFace({
    required int code,
    required bool faceDown,
    bool deckTop = false,
  }) {
    if (code == _code && faceDown == _faceDown && deckTop == _deckTop) {
      // 内容不变：图片可能因加载失败/隐藏而缺失，幂等地补一次请求。
      _requestImage();
      return;
    }
    final faceChanged = code != _code || faceDown != _faceDown;
    _code = code;
    _faceDown = faceDown;
    _deckTop = deckTop;
    if (faceChanged) {
      _disposeImage();
      _imageRequested = false;
    }
    _requestImage();
  }

  void _disposeImage() {
    _image?.dispose();
    _image = null;
  }

  bool get _faceVisible => _bodyVisible && !_faceDown && _code > 0;

  @override
  void onMount() {
    super.onMount();
    // 热重载/重挂载：组件实例可能被复用，复位卸载闭锁并补取卡图。
    _disposed = false;
    _imageRequested = false;
    _requestImage();
  }

  @override
  void onRemove() {
    _disposed = true;
    _imageRequested = false;
    _disposeImage();
    super.onRemove();
  }

  /// 表侧卡请求卡图：先查缓存（命中同步换面），否则异步加载。
  ///
  /// 卡图来自统一缓存 [CardImageLoader]，持有的是**克隆**：缓存 LRU
  /// 驱逐会 dispose 原图，长持有必须自持，换卡/卸载时自行释放。
  void _requestImage() {
    if (_image != null || !isMounted || !_faceVisible || _imageRequested) {
      return;
    }
    final game = findGame();
    if (game is! DuelFieldGame) return;
    final cached = game.getCachedCardImage(_code);
    if (cached != null) {
      _image = cached.clone();
      return;
    }
    if (!_asyncFaceLoad) return;
    _imageRequested = true;
    final requestedCode = _code;
    game.loadCardImage(_code).then((image) {
      // A→B 换卡竞态：慢请求返回时卡可能已换，仅当仍是同一张才采用。
      if (_disposed || _code != requestedCode || _faceDown) return;
      if (image == null) {
        _imageRequested = false;
        return;
      }
      _image = image.clone();
    });
  }

  // ───────────────────────── 表示形式 / 数值 ─────────────────────────

  bool _showStats = false;
  bool _statsAreDefense = false;
  int? _attack;
  int? _defense;

  /// 守备表示：卡体横置 90°（魔陷卡由调用方保持 false）。
  bool rotated = false;

  /// ATK/DEF 角标；[visible] 由调用方判断（表侧怪兽）。
  void setStats({
    required bool visible,
    required bool defense,
    int? attack,
    int? defenseValue,
  }) {
    _showStats = visible;
    _statsAreDefense = defense;
    _attack = attack;
    _defense = defenseValue;
  }

  // ───────────────────────── 角标 / 描边 ─────────────────────────

  int? _chainSequence;
  double? _chainClearAt;
  double _time = 0;

  /// 左上角连锁序号（null 隐藏）。
  set chainSequence(int? value) {
    if (value == _chainSequence) return;
    if (value != null) {
      // 徽标首次出现时从零开始计时（update 只在徽标存活期推进时钟）。
      if (_chainSequence == null) _time = 0;
      _chainSequence = value;
      _chainClearAt = null;
    } else {
      _chainClearAt ??= _time;
    }
  }

  int? get chainSequence => _chainSequence;

  /// 右上角红色圆圈提醒。
  bool alert = false;

  /// 右下角数量（牌堆剩余张数 / 超量素材数）；null = 隐藏。
  int? count;

  /// 外部指定的描边色（如手牌选中态）；null 时回到 [selected]/[selectable]。
  void setBorder({Color? color, double width = 1.5}) {
    _borderColor = color;
    _borderWidth = width;
  }

  Color? _borderColor;
  double _borderWidth = 1.5;

  /// 已选中（亮青描边）。
  set selected(bool value) => _selected = value;
  bool _selected = false;

  /// 可选中（弱一档的青色描边）。
  set selectable(bool value) => _selectable = value;
  bool _selectable = false;

  /// 置灰（就地选择中非高亮卡）。
  bool dimmed = false;

  /// 卡体外发光（手牌激活态）；null = 不画。
  Color? glowColor;

  /// 主点击监听器；null = 主点击不归本卡（飞牌、空槽位）。
  ///
  /// 与 CardWidget 一致：卡片只负责「我被点到了」，具体语义（选卡 /
  /// 检视 / 放置 / 手牌下标）由注入方在闭包里决定。
  VoidCallback? onTap;

  /// hover 状态监听器（true = 指针进入，false = 离开/取消）。
  ValueChanged<bool>? onHoverChanged;

  /// 右键/辅助点击监听器。
  VoidCallback? onSecondaryTap;

  /// 命中区相对卡体外扩的尺寸（局部单位）；手牌用它补足触控/悬浮面积。
  double hitPaddingX = 0;
  double hitPaddingY = 0;

  bool get _hasAnyInput =>
      onTap != null || onHoverChanged != null || onSecondaryTap != null;

  @override
  bool containsLocalPoint(Vector2 point) {
    if (!isVisible || !_hasAnyInput) return false;
    return point.x >= -hitPaddingX &&
        point.x <= size.x + hitPaddingX &&
        point.y >= -hitPaddingY &&
        point.y <= size.y + hitPaddingY;
  }

  @override
  void onTapDown(TapDownEvent event) {
    // 只有 hover/右键监听时不霸占主点击：让下层（如空槽位）继续接收。
    if (onTap == null) event.continuePropagation = true;
  }

  @override
  void onTapUp(TapUpEvent event) => onTap?.call();

  @override
  void onHoverEnter() => onHoverChanged?.call(true);

  @override
  void onHoverExit() => onHoverChanged?.call(false);

  /// 按下鼠标时 Flame 会取消 hover（Flutter 不再派发 HoverEvent）。
  @override
  void onHoverCancel() => onHoverChanged?.call(false);

  @override
  void onSecondaryTapUp(SecondaryTapUpEvent event) => onSecondaryTap?.call();

  double _opacity = 1;

  @override
  double get opacity => _opacity;

  @override
  set opacity(double value) {
    final v = value.clamp(0.0, 1.0).toDouble();
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
  }

  @override
  void update(double dt) {
    super.update(dt);
    // 仅徽标存活期推进时钟：清除计时以徽标清除的时刻为基准。
    if (_chainSequence != null) _time += dt;
  }

  // ───────────────────────── 绘制 ─────────────────────────

  @override
  void render(Canvas canvas) {
    final w = size.x;
    final h = size.y;
    if (w <= 0 || h <= 0 || _opacity <= 0.001) return;

    final faded = _opacity < 0.999;
    if (faded) {
      canvas.saveLayer(
        Rect.fromLTWH(-16, -16, w + 32, h + 32),
        Paint()..color = Colors.white.withValues(alpha: _opacity),
      );
    }

    // 卡体：守备横置时整体旋转（沿用卡槽既有的 90° + 0.74 视觉）。
    canvas.save();
    canvas.translate(w / 2, h / 2);
    if (rotated) {
      canvas.rotate(math.pi / 2);
      canvas.scale(0.74, 0.74);
    }
    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    _paintGlow(canvas, rect);
    _paintBody(canvas, rect);
    canvas.restore();

    // 角标始终竖直，不随横置旋转。
    _paintStats(canvas, w, h);
    _paintAlert(canvas, w, h);
    _paintCount(canvas, w, h);
    _paintBorder(canvas, w, h);
    _paintChainBadge(canvas);

    if (faded) canvas.restore();
  }

  /// 卡体外发光：画在卡体下方，随卡体的位移/旋转/缩放一起变换。
  void _paintGlow(Canvas canvas, Rect rect) {
    final color = glowColor;
    if (color == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(4), const Radius.circular(8)),
      _glowPaint..color = color,
    );
  }

  void _paintBody(Canvas canvas, Rect rect) {
    if (!_bodyVisible) return;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(_radius));
    if (_faceDown) {
      if (_deckTop) {
        _paintDeckBack(canvas, rect, rrect);
      } else {
        _paintCardBack(canvas, rect, rrect);
      }
      return;
    }
    final image = _image;
    if (image == null) {
      // 飞行卡只查缓存：没命中就先画卡背（转瞬即逝，占位色更突兀）。
      if (!_asyncFaceLoad) {
        _paintCardBack(canvas, rect, rrect);
        return;
      }
      // 占位：棕色背景 + 卡号。
      canvas.drawRRect(rrect, _placeholderPaint);
      _codePaint.render(
        canvas,
        '$_code',
        Vector2(rect.center.dx, rect.center.dy),
        anchor: Anchor.center,
      );
      return;
    }
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      _imagePaint,
    );
    canvas.restore();
    canvas.drawRRect(rrect, _faceBorderPaint);
  }

  /// 里侧卡背：与 Widget 侧共用同一画法（烘成 Sprite 后缩放）。
  void _paintCardBack(Canvas canvas, Rect rect, RRect rrect) {
    final sprite = CardPaint.cardBackSprite();
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawImageRect(sprite.image, sprite.src, rect, _imagePaint);
    canvas.restore();
  }

  /// 卡组顶卡背（卡组/额外卡组的「一叠」语义，与普通里侧卡区分）。
  void _paintDeckBack(Canvas canvas, Rect rect, RRect rrect) {
    canvas.drawRRect(
      rrect,
      Paint()..shader = _deckBackGradient.createShader(rect),
    );

    canvas.save();
    canvas.clipRRect(rrect);

    final shortSide = rect.shortestSide;
    final step = shortSide * 0.1515;
    for (
      double x = rect.left - rect.height;
      x < rect.right + rect.height;
      x += step
    ) {
      canvas.drawLine(
        Offset(x, rect.bottom),
        Offset(x + rect.height, rect.top),
        _deckStripePaint,
      );
    }

    for (final factor in const [0.18, 0.30, 0.44]) {
      canvas.drawCircle(
        rect.center,
        shortSide * factor,
        _deckRingPaint..strokeWidth = factor == 0.44 ? 1.2 : 1.0,
      );
    }

    final half = shortSide * 0.2273;
    final center = rect.center;
    final diamond = Path()
      ..moveTo(center.dx, center.dy - half)
      ..lineTo(center.dx + half, center.dy)
      ..lineTo(center.dx, center.dy + half)
      ..lineTo(center.dx - half, center.dy)
      ..close();
    canvas.drawPath(diamond, _deckDiamondFillPaint);
    canvas.drawPath(diamond, _deckDiamondStrokePaint);

    canvas.restore();

    canvas.drawRRect(rrect, _deckBorderPaint);
  }

  /// ATK/DEF 角标：右上角，粉色 ATK / 青色 DEF（数值未知时只显示标签）。
  void _paintStats(Canvas canvas, double w, double h) {
    if (!_showStats || !_faceVisible) return;
    final label = _statsAreDefense ? 'DEF' : 'ATK';
    final value = _statsAreDefense ? _defense : _attack;
    final text = value == null ? label : '$label $value';
    final paint = _statsAreDefense ? _defTextPaint : _atkTextPaint;
    final metrics = paint.getLineMetrics(text);
    final badgeW = metrics.width + 8;
    const badgeH = 13.0;
    final badgeX = w - 2 - badgeW;
    const badgeY = 2.0;
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(badgeX, badgeY, badgeW, badgeH),
      const Radius.circular(4),
    );
    canvas.drawRRect(badgeRect, _badgeBgPaint);
    canvas.drawRRect(
      badgeRect,
      _statsAreDefense ? _defBadgeBorderPaint : _atkBadgeBorderPaint,
    );
    paint.render(
      canvas,
      text,
      Vector2(badgeX + badgeW / 2, badgeY + badgeH / 2),
      anchor: Anchor.center,
    );
  }

  /// 可发动/需响应提示：右上角红点（深色底圈 + 红色圆点）。
  void _paintAlert(Canvas canvas, double w, double h) {
    if (!alert) return;
    final center = Offset(w - 6, 6);
    canvas.drawCircle(center, 5.5, _alertBorderPaint);
    canvas.drawCircle(center, 4.0, _alertDotPaint);
  }

  /// 区域堆数量：右下角深色圆角小徽 + Orbitron 数字。
  void _paintCount(Canvas canvas, double w, double h) {
    final value = count;
    if (value == null) return;
    final text = '$value';
    final metrics = _countTextPaint.getLineMetrics(text);
    const padX = 5.0;
    const badgeH = 14.0;
    final badgeW = metrics.width + padX * 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w - 2 - badgeW, h - badgeH, badgeW, badgeH),
      const Radius.circular(7),
    );
    canvas.drawRRect(rect, _countBadgePaint);
    _countTextPaint.render(
      canvas,
      text,
      Vector2(rect.center.dx, rect.center.dy),
      anchor: Anchor.center,
    );
  }

  void _paintBorder(Canvas canvas, double w, double h) {
    final radius = Radius.circular(_radius);
    final rrect = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, h), radius);
    final color = _borderColor;
    if (color != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _borderWidth,
      );
    } else if (_selected || _selectable) {
      final ring = _selectRingColor.withValues(alpha: _selected ? 1.0 : 0.55);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = _selected ? 2.0 : 1.5,
      );
    }
    if (dimmed) {
      canvas.drawRRect(rrect, _dimPaint);
    }
  }

  /// 连锁序号徽标：卡片左上角压边金徽；序号消失后停留 1s 再淡出 0.3s。
  void _paintChainBadge(Canvas canvas) {
    final order = _chainSequence;
    if (order == null) return;

    var alpha = 1.0;
    final clearAt = _chainClearAt;
    if (clearAt != null) {
      const linger = 1.0;
      const fade = 0.3;
      final elapsed = _time - clearAt;
      if (elapsed >= linger + fade) {
        _chainSequence = null;
        _chainClearAt = null;
        return;
      }
      if (elapsed > linger) alpha = 1.0 - (elapsed - linger) / fade;
    }

    const center = Offset.zero;
    const radius = 11.0;
    canvas.saveLayer(
      Rect.fromCircle(center: center, radius: radius + 6),
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawCircle(center, radius + 2, _chainGlowPaint);
    canvas.drawCircle(center, radius, _chainFillPaint);
    canvas.drawCircle(center, radius, _chainBorderPaint);
    _chainTextPaint.render(
      canvas,
      '$order',
      Vector2(center.dx, center.dy),
      anchor: Anchor.center,
    );
    canvas.restore();
  }
}
