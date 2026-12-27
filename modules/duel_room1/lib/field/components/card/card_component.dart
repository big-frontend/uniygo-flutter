import 'dart:async' as async;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart' show Transform2D;
import 'package:flutter/material.dart' hide Matrix4;
import 'package:biz/components/card_image.dart';

import '../../duel_field_game.dart';
import 'card_chain_effect.dart';
import 'card_back.dart';
import 'card_badge.dart';
import 'card_foreground.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

/// 单张卡的**纯 UI**：只回答「这张卡画成什么样」。
///
/// 状态一律由外部判断后传入；卡片自己不做任何游戏逻辑判断：
/// 1. 卡面渲染（表侧取卡图，里侧/未知取卡背，卡组顶卡取卡组背）；
/// 2. 守备表示时整张卡横置 90°（沿用场地卡槽既有的 0.74 缩放）；
/// 3. 表侧怪兽右上角显示星级、阶级或连接值，底部居中显示 ATK/DEF；
/// 4. 左上角连锁序列徽标（序号消失后停留 1s 再淡出 0.3s）；
/// 5. 右上角提示红点、右下角数量角标由 [CardBadge] 绘制；外发光、描边/
///    置灰状态层与前景图由 [CardForeground] 负责；
/// 6. 可选的主点击 / hover / 右键监听（与 CardWidget 同一职责边界：
///    卡只回答「我有没有被点到/悬浮」，选卡/检视/放置等语义由注入方闭包
///    决定）。
///
/// 位置、生命周期、UI 状态决策**不在这里**——那些属于场上卡层
/// （ZoneGridComponent）、手牌栏（HandFanComponent）与飞牌动画；
/// 卡槽（[SlotComponent]）只负责挂载与 hover 缩放。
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
    bool asyncFaceLoad,
    Vector2 size,
    Anchor anchor,
  ) : super(size: size, anchor: anchor) {
    _cardBack = CardBack(
      owner: this,
      width: size.x,
      height: size.y,
      radius: _radius,
    );
    _cardImage = CardImage(
      width: size.x,
      height: size.y,
      radius: _radius,
      asyncFaceLoad: asyncFaceLoad,
      decodeWidth: 256,
      code: _code,
      faceDown: _faceDown,
    )..priority = 1;
    _cardBadge = CardBadge(owner: this, width: size.x, height: size.y);
    _cardForeground = CardForeground(
      owner: this,
      width: size.x,
      height: size.y,
      radius: _radius,
    );
    addAll([_cardBack, _cardImage, _cardBadge, _cardForeground]);
  }

  // ───────────────────────── 卡面 ─────────────────────────

  int _code;
  bool _faceDown;
  bool _deckTop;
  final double _radius;
  late final CardImage _cardImage;
  late final CardBack _cardBack;
  late final CardBadge _cardBadge;
  late final CardForeground _cardForeground;

  int get code => _code;
  bool get faceDown => _faceDown;
  bool get deckTop => _deckTop;

  // 供 CardBack / CardBadge 子组件读取的只读视觉状态。
  double get cardRadius => _radius;
  bool get showStats => _showStats;
  bool get statsAreDefense => _statsAreDefense;
  int? get level => _level;
  int? get rank => _rank;
  int? get linkValue => _linkValue;
  int? get attackValue => _attack;
  int? get defenseValue => _defense;
  int? get baseAttack => _baseAttack;
  int? get baseDefense => _baseDefense;
  int? get lscale => _lscale;
  int? get rscale => _rscale;
  bool get isSelected => _selected;
  bool get isSelectable => _selectable;
  Color? get borderColor => _borderColor;
  double get borderWidth => _borderWidth;
  CardChainEffect get chainEffect => _chainEffect;

  /// 卡图/卡背是否绘制（空槽位只画槽位底与角标时为 false）。
  bool get bodyVisible => _cardImage.bodyVisible;

  /// 显示/隐藏卡体；隐藏时释放卡图克隆（空槽位不占 GPU 内存）。
  void setBodyVisible(bool value) => _cardImage.bodyVisible = value;

  /// 卡号 + 表示形式 + 是否卡组顶卡；变化才重取卡图。
  void setFace({
    required int code,
    required bool faceDown,
    bool deckTop = false,
  }) {
    _code = code;
    _faceDown = faceDown;
    _deckTop = deckTop;
    _cardImage.setFace(code: code, faceDown: faceDown);
  }

  // ───────────────────────── 表示形式 / 数值 ─────────────────────────

  bool _showStats = false;
  bool _statsAreDefense = false;
  int? _level;
  int? _rank;
  int? _linkValue;
  int? _attack;
  int? _defense;
  int? _baseAttack;
  int? _baseDefense;
  int? _lscale;
  int? _rscale;

  /// 守备表示：卡体横置 90°（魔陷卡由调用方保持 false）。
  bool _rotated = false;
  bool get rotated => _rotated;
  set rotated(bool value) {
    if (_rotated == value) return;
    _rotated = value;
    _cardImage.rotated = value;
  }

  /// 星级/阶级/连接值 + ATK/DEF（含基础值）角标；[visible] 由调用方判断（表侧怪兽）。
  void setStats({
    required bool visible,
    required bool defense,
    int? level,
    int? rank,
    int? linkValue,
    int? attack,
    int? defenseValue,
    int? baseAttack,
    int? baseDefense,
  }) {
    _showStats = visible;
    _statsAreDefense = defense;
    _level = level;
    _rank = rank;
    _linkValue = linkValue;
    _attack = attack;
    _defense = defenseValue;
    _baseAttack = baseAttack;
    _baseDefense = baseDefense;
  }

  /// 灵摆刻度（左/右）；非灵摆传 null/0。
  void setPendulumScales({int? lscale, int? rscale}) {
    _lscale = lscale;
    _rscale = rscale;
  }

  /// 卡上指示物（counterType -> 数量）；空 = 无指示物角标。
  Map<int, int> _counters = const {};
  Map<int, int> get counters => _counters;
  set counters(Map<int, int> value) {
    _counters = Map.unmodifiable(value);
  }

  /// 指示物总数（卡面只显示总量，明细看检视面板）。
  int get counterTotal =>
      _counters.values.fold<int>(0, (sum, count) => sum + count);

  // ───────────────────────── 角标 / 描边 ─────────────────────────

  final CardChainEffect _chainEffect = CardChainEffect();

  /// 左上角连锁序号（null 隐藏）。
  set chainSequence(int? value) {
    if (value == null && chainFailure != null) {
      _chainEffect.clearImmediately();
    } else {
      _chainEffect.sequence = value;
    }
  }

  int? get chainSequence => _chainEffect.sequence;

  /// 非空时由 [CardForeground] 绘制发动无效或效果无效的覆盖层。
  ChainFailure? chainFailure;

  /// 本次离场是否由破坏导致；true 时覆盖层改用裂纹破坏样式（无需先有失败）。
  bool chainDestroyed = false;

  /// 右上角红点。实战中由场地层标记有可用动作的牌堆。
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

  /// 手牌栏先统一绘制所有卡的柔光，避免后绘卡的阴影/柔光盖到前卡。
  /// 普通场卡仍由自己的前景层绘制。
  bool glowRenderedByParent = false;

  /// 在父组件的背景阶段绘制柔光，复用卡体变换与透明度。
  ///
  /// [worldTransform] 可选：父级在自身坐标系（未进入卡体局部变换）里统一
  /// 绘制柔光时传入卡体相对父级的全局变换（位置/旋转/缩放）；不传时按
  /// [decorator] 以组件自身局部坐标绘制（普通场卡前景层调用）。
  void renderOuterGlow(Canvas canvas, {Transform2D? worldTransform}) {
    if (!isVisible || _opacity <= 0.001) return;
    void paint(Canvas c) =>
        _cardForeground.renderOuterGlow(c, worldTransform: worldTransform);
    if (worldTransform != null) {
      // 父级调用：无需再套组件自身 decorator（那会二次应用卡体位姿）。
      if (_opacity >= 0.999) {
        paint(canvas);
        return;
      }
      canvas.saveLayer(
        null,
        Paint()..color = Colors.white.withValues(alpha: _opacity),
      );
      paint(canvas);
      canvas.restore();
      return;
    }
    decorator.applyChain((c) {
      if (_opacity >= 0.999) {
        paint(c);
        return;
      }
      c.saveLayer(
        null,
        Paint()..color = Colors.white.withValues(alpha: _opacity),
      );
      paint(c);
      c.restore();
    }, canvas);
  }

  /// 主点击监听器；null = 主点击不归本卡（飞牌、空槽位）。
  ///
  /// 与 CardWidget 一致：卡片只负责「我被点到了」，具体语义（选卡 /
  /// 检视 / 放置 / 手牌下标）由注入方在闭包里决定。
  VoidCallback? onTap;

  /// hover 状态监听器（true = 指针进入，false = 离开/取消）。
  ValueChanged<bool>? onHoverChanged;

  /// 右键/辅助点击监听器。
  VoidCallback? onSecondaryTap;

  /// 长按监听器（触屏端「按住预览」：不触发主点击）。
  VoidCallback? onLongPress;

  /// 长按判定阈值：与系统 LongPress 默认时长接近。
  static const _longPressDelay = Duration(milliseconds: 420);
  async.Timer? _longPressTimer;
  bool _longPressFired = false;

  /// 命中区相对卡体外扩的尺寸（局部单位）；手牌用它补足触控/悬浮面积。
  double hitPaddingX = 0;
  double hitPaddingY = 0;

  bool get _hasAnyInput =>
      onTap != null ||
      onHoverChanged != null ||
      onSecondaryTap != null ||
      onLongPress != null;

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
    // 只有 hover/右键/长按监听时不霸占主点击：让下层（如空槽位）继续接收。
    if (onTap == null && onLongPress == null) {
      event.continuePropagation = true;
    }
    _longPressTimer?.cancel();
    _longPressFired = false;
    if (onLongPress != null) {
      _longPressTimer = async.Timer(_longPressDelay, () {
        _longPressTimer = null;
        _longPressFired = true;
        onLongPress?.call();
      });
    }
  }

  @override
  void onTapUp(TapUpEvent event) {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    if (_longPressFired) {
      _longPressFired = false;
      return;
    }
    onTap?.call();
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _longPressFired = false;
  }

  @override
  void onRemove() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    super.onRemove();
  }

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
    _chainEffect.update(dt);
  }

  // ───────────────────────── 绘制 ─────────────────────────

  @override
  void renderTree(Canvas canvas) {
    if (_opacity <= 0.001) return;
    if (_opacity >= 0.999) {
      super.renderTree(canvas);
      return;
    }
    canvas.saveLayer(
      null,
      Paint()..color = Colors.white.withValues(alpha: _opacity),
    );
    super.renderTree(canvas);
    canvas.restore();
  }
}
