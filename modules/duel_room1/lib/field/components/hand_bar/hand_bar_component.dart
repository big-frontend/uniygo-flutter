import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flutter/material.dart';

import '../../duel_field_game.dart';
import '../../util/hand_fan_layout.dart';
import '../card/card_component.dart';
import 'hand.dart';

/// 手牌栏组件（Flame 版 HandCardsBar）：己方底部 / 对方顶部各一个实例，
/// 挂在 camera.viewport（屏幕空间，卡尺寸不随场地相机缩放）。
///
/// 手牌栏直接持有 [CardComponent]（不再有单卡包装组件）：
/// - 按 [HandFanLayout] 扇形（凸弧 + 放射旋转 + 超宽重叠压缩）布设手牌；
/// - 快照差分更新（[applySnapshot]），不销毁重建，保留卡图缓存与动效；
/// - 上浮/放大回弹、洗牌横向偏移、激活态底层发光；
/// - 主点击 / hover / 右键都收敛在 [CardComponent]（卡体自己判命中）；
///   本组件只负责 hover 互斥取最上层，以及把回调翻成手牌下标；
/// - 抽卡/发牌飞行期间的逐张隐藏与落地揭示（[concealTrailing]/[reveal]）；
/// - 向 widget 层提供选中卡的屏幕矩形（Flutter 操作菜单锚定，拉式查询）。
///
/// 本组件以整个游戏画布为自身尺寸（position 恒为原点），
/// 子卡坐标 = 视口/屏幕坐标，与 DuelFieldGame.worldToWidget 同一空间。
class HandBarComponent extends PositionComponent
    with HasGameReference<DuelFieldGame> {
  HandBarComponent({
    required this.isSelfSide,
    this.onCardTap,
    this.onCardSecondaryTap,
  });

  /// 是否为己方（底部）手牌栏；false 为对方（顶部，不响应交互）。
  final bool isSelfSide;

  /// 点击手牌回调（index, code）；对方手牌栏为 null（不可交互）。
  final void Function(int index, int code)? onCardTap;

  /// 右键（辅助点击）手牌回调（index, code）；对方手牌栏为 null。
  final void Function(int index, int code)? onCardSecondaryTap;

  void relayout() => _relayout();

  bool _barVisible = false;

  /// 手牌栏整体是否可见（HUD 可见性跟随对局阶段：
  /// 猜拳/等待阶段场地页作背景时隐藏）。
  bool get barVisible => _barVisible;

  set barVisible(bool value) {
    if (value == _barVisible) return;
    _barVisible = value;
    // 主点击已收敛到 CardComponent.onTap：可见性变化时同步卡的输入开关，
    // 避免隐藏期间/隐藏后仍能点到手牌。
    for (final entry in _cards) {
      _syncCardInput(entry);
    }
    if (!value) _clearHover();
  }

  final List<_HandCard> _cards = [];
  HandSnapshot _snap = const HandSnapshot.empty();
  int _lastShuffleTick = 0;

  /// 当前 hover 的卡（同一时间最多一张；重叠扇形取最上层）。
  _HandCard? _hoveredCard;

  /// 洗牌动效的每卡随机横向偏移（与 _cards 对齐）。
  List<double> _shuffleOffsets = const [];
  Effect? _shuffleFx;

  /// 抽卡/发牌动画期间处于隐藏态的手牌下标（飞行落地逐张揭示）。
  final Set<int> _concealed = {};

  /// 隐藏已持续的时长（秒）。超过 [_concealTimeout] 就强制揭示：
  /// 飞行事件被合并/丢弃时（历史上就踩过「先 remove 再读」的坑）不该让
  /// 整只手牌永久不可见，这里做兜底。
  double _concealedAge = 0;
  static const double _concealTimeout = 3;

  /// 手牌栏高度（与原 Flutter 版一致）。
  static const double barHeight = 96;

  /// 卡底与屏边的间距。
  static const double bottomPadding = -20;

  static final _bounceCurve = const Cubic(0.34, 1.56, 0.64, 1);

  /// 手牌命中/悬浮区外扩：卡 64×90 + 24 后覆盖 112×138，
  /// 既保留扇形间隙可点，也保证 hover 上浮 22px 后指针不会掉出。
  static const double _cardHitPadding = 24;

  static const _cyan = Color(0xFF00F0FF);
  static const _gold = Color(0xFFFFD700);

  /// 手牌基准线 y（凸弧两侧卡的卡心 y，屏幕坐标）。
  ///
  /// 对方手牌是我方手牌关于屏幕水平中线的严格镜像：
  /// - 我方贴屏底（让开 [edgeInset] 底部安全区，出血 [bottomPadding]）；
  /// - 对方贴屏顶，间距与底部一致（恒等式
  ///   viewportHeight - baseLineY_opp == baseLineY_self 成立）。
  static double baseLineYFor({
    required bool isSelfSide,
    required double viewportHeight,
    required double edgeInset,
  }) {
    return isSelfSide
        ? viewportHeight -
              edgeInset -
              bottomPadding -
              HandFanLayout.cardHeight / 2
        : edgeInset + bottomPadding + HandFanLayout.cardHeight / 2;
  }

  /// 手牌栏的屏幕像素高度。
  double get visualBarHeight => barHeight;

  /// 某张手牌的卡体（测试 / 调试用）。
  @visibleForTesting
  CardComponent? cardOf(int index) =>
      index >= 0 && index < _cards.length ? _cards[index].card : null;

  /// 同步组件尺寸为屏幕尺寸（缩放恒为 1:1）。
  void _syncScreenSize() {
    scale = Vector2.all(1.0);
    size.setFrom(game.size);
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    _syncScreenSize();
    // 可见性/挂载晚于首份快照时（页面监听注册早于游戏加载完成）补齐。
    barVisible = game.handBarsVisible;
    applySnapshot(isSelfSide ? game.snapshot.selfHand : game.snapshot.oppHand);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _syncScreenSize();
    _relayout();
  }

  @override
  void update(double dt) {
    super.update(dt);
    // 栏被阶段 HUD 隐藏时清掉 hover，避免重新出现时残留上浮。
    if (!barVisible && _hoveredCard != null) _clearHover();
    // 隐藏超时兜底：正常飞行 300~400ms 就会逐张揭示，3s 还藏着说明
    // 动画没播起来（事件被丢弃），强制揭示，避免「手牌不显示」。
    if (_concealed.isEmpty) {
      _concealedAge = 0;
    } else {
      _concealedAge += dt;
      if (_concealedAge > _concealTimeout) revealAll();
    }
  }

  // ───────────────────────── 快照 ─────────────────────────

  /// 快照差分更新：数量变化才增删卡，其余原地更新。
  void applySnapshot(HandSnapshot snap) {
    _snap = snap;
    // 张数对齐：多退少补（抽/丢/回收都会改变张数）。
    while (_cards.length < snap.codes.length) {
      final index = _cards.length;
      _cards.add(_HandCard(index: index, card: _createCard(index)));
    }
    while (_cards.length > snap.codes.length) {
      final entry = _cards.removeLast();
      _concealed.remove(entry.index);
      if (identical(_hoveredCard, entry)) _hoveredCard = null;
      entry.dispose();
    }
    for (var i = 0; i < _cards.length; i++) {
      final entry = _cards[i];
      final stateChanged =
          entry.selected != (snap.selectedIndex == i) ||
          entry.highlighted != snap.highlightedIndices.contains(i) ||
          entry.checked != snap.checkedIndices.contains(i);
      entry
        ..code = snap.codes[i]
        ..selected = snap.selectedIndex == i
        ..highlighted = snap.highlightedIndices.contains(i)
        ..checked = snap.checkedIndices.contains(i)
        ..dimmed =
            snap.highlightedIndices.isNotEmpty &&
            !snap.highlightedIndices.contains(i)
        ..concealed = _concealed.contains(i);
      entry.card
        ..priority = i
        ..isVisible = !entry.concealed
        ..setFace(code: entry.code, faceDown: !snap.faceUp)
        ..chainSequence = snap.chainOrderByIndex[i];
      if (stateChanged) _animateState(entry);
      _syncCardStyle(entry);
      _syncCardInput(entry);
    }
    // 洗牌信号：变化且张数稳定（张数也变了说明是抽/丢引发的快照，
    // 原 Flutter 版同样以 tick 为准）时播放一次洗牌动效。
    if (snap.shuffleTick != _lastShuffleTick) {
      _lastShuffleTick = snap.shuffleTick;
      _startShuffle();
    }
    _relayout();
  }

  CardComponent _createCard(int index) {
    // 直接复用 CardComponent：位置/旋转/缩放都以卡中心为轴。
    final card =
        CardComponent(
            width: HandFanLayout.cardWidth,
            height: HandFanLayout.cardHeight,
            radius: 5,
            anchor: Anchor.center,
          )
          ..priority = index
          ..hitPaddingX = _cardHitPadding
          ..hitPaddingY = _cardHitPadding;
    add(card);
    return card;
  }

  /// 扇形排布：每卡基准中心 + 放射角；下标大的压在上面（priority）。
  ///
  /// 全部在屏幕坐标内计算：size 即屏幕尺寸。
  void _relayout() {
    if (_cards.isEmpty) return;
    // 未挂载（测试/构造期快照预填）时无 game 可取，按无安全区兜底；
    // 挂载后 onLoad/onGameResize 会触发重排补齐。
    final safeRect = isMounted
        ? game.safeRect
        : Rect.fromLTWH(0, 0, size.x, size.y);
    final geometry = HandBarViewportGeometry.resolve(
      viewport: Size(size.x, size.y),
      safeRect: safeRect,
    );
    final layout = HandFanLayout(
      count: _cards.length,
      maxWidth: geometry.maxWidth,
      // 对方手牌栏镜像排布（右→左），使新抽卡（trailing 下标）落在
      // 对方手牌左端，与对方左侧卡组飞入方向一致。
      mirrored: !isSelfSide,
    );
    // 双方手牌关于屏幕水平中线严格镜像：己方底对齐贴屏底
    //（让开 Home 指示条安全区），对方贴屏顶且间距一致；
    // 凸弧各自朝向场地中心（己方向上、对方向下），倾斜角倒影。
    final baseLineY = baseLineYFor(
      isSelfSide: isSelfSide,
      viewportHeight: size.y,
      edgeInset: geometry.edgeInset,
    );
    for (var i = 0; i < _cards.length; i++) {
      final entry = _cards[i];
      entry.baseCenter.setValues(
        geometry.centerX + layout.centerDx(i),
        baseLineY + layout.centerAt(i).dy,
      );
      entry.card.angle = layout.angleAt(i);
      _syncPosition(entry);
    }
  }

  /// 合成卡的位置：扇形基准 + 洗牌偏移 - 上浮。
  void _syncPosition(_HandCard entry) {
    entry.card.position.setFrom(entry.baseCenter);
    entry.card.position.x += entry.shuffleDx;
    entry.card.position.y -= entry.lift;
  }

  void _syncCardStyle(_HandCard entry) {
    final active = entry.selected || entry.hovered;
    final lit = active || entry.highlighted || entry.checked;
    entry.card
      ..setBorder(color: lit ? _cyan : _gold, width: entry.checked ? 2.5 : 1.5)
      ..dimmed = entry.dimmed
      ..glowColor = lit
          ? _cyan.withValues(alpha: entry.checked ? 0.9 : 0.7)
          : Colors.black.withValues(alpha: 0.7);
  }

  bool _isEntryInteractive(_HandCard entry) =>
      barVisible && isSelfSide && !entry.concealed && onCardTap != null;

  /// 把主点击/hover/右键监听写给卡体（null = 该输入不归本卡）。
  void _syncCardInput(_HandCard entry) {
    final interactive = _isEntryInteractive(entry);
    if (!interactive && identical(_hoveredCard, entry)) _clearHover();
    entry.card
      ..onTap = interactive
          ? () => onCardTap?.call(entry.index, entry.code)
          : null
      // 重叠手牌可能同时 hover 多张，这里统一取最上层（下标最大）。
      ..onHoverChanged = interactive ? (_) => _refreshHoveredCard() : null
      ..onSecondaryTap = interactive && onCardSecondaryTap != null
          ? () {
              if (!game.contextMenuEnabled) return;
              onCardSecondaryTap?.call(entry.index, entry.code);
            }
          : null;
  }

  /// 上浮/放大动效：从当前值起播，中途反向不跳变。
  void _animateState(_HandCard entry) {
    _syncCardStyle(entry);
    entry.liftFx?.removeFromParent();
    entry.scaleFx?.removeFromParent();
    final active = entry.selected || entry.hovered;
    final targetLift = active
        ? HandFanLayout.activeLift
        : entry.highlighted
        ? HandFanLayout.highlightLift
        : 0.0;
    final targetScale = active ? HandFanLayout.activeScale : 1.0;
    final startLift = entry.lift;
    entry.liftFx = FunctionEffect<CardComponent>((_, progress) {
      entry.lift = startLift + (targetLift - startLift) * progress;
      _syncPosition(entry);
    }, CurvedEffectController(0.25, _bounceCurve));
    entry.scaleFx = ScaleEffect.to(
      Vector2.all(targetScale),
      CurvedEffectController(0.25, _bounceCurve),
    );
    entry.card.addAll([entry.liftFx!, entry.scaleFx!]);
  }

  /// 洗牌动效：每卡随机横向偏移（约 ±1.5 卡位）往返一次，500ms。
  void _startShuffle() {
    if (_cards.length < 2) return;
    final rnd = math.Random();
    _shuffleOffsets = List.generate(
      _cards.length,
      (_) => (rnd.nextDouble() * 2 - 1) * 108.0,
    );
    _shuffleFx?.removeFromParent();
    _shuffleFx = FunctionEffect<HandBarComponent>((target, progress) {
      // 0 → 1 → 0：先换位再回位。
      final s = math.sin(progress * math.pi);
      for (var i = 0; i < _cards.length; i++) {
        _cards[i].shuffleDx = i < _shuffleOffsets.length
            ? _shuffleOffsets[i] * s
            : 0.0;
        _syncPosition(_cards[i]);
      }
    }, CurvedEffectController(0.5, Curves.linear));
    add(_shuffleFx!);
  }

  // ───────────────────────── 交互 ─────────────────────────

  /// hover 状态变化后重算「最上层 hover 卡」。
  ///
  /// 重叠手牌可能同时 isHovered；上浮动效只允许一张卡，取渲染在最上层
  /// （下标最大）的那张。卡片自己判 hover，栏只做互斥收口。
  void _refreshHoveredCard() {
    _HandCard? target;
    for (final entry in _cards) {
      if (!_isEntryInteractive(entry)) continue;
      if (!entry.card.isHovered) continue;
      if (target == null || entry.index > target.index) target = entry;
    }
    if (identical(target, _hoveredCard)) return;
    final previous = _hoveredCard;
    _hoveredCard = target;
    if (previous != null) {
      previous.hovered = false;
      _animateState(previous);
    }
    if (target != null) {
      target.hovered = true;
      _animateState(target);
    }
  }

  void _clearHover() {
    final previous = _hoveredCard;
    if (previous == null) return;
    _hoveredCard = null;
    previous.hovered = false;
    _animateState(previous);
  }

  // ───────────────────────── 抽卡/发牌飞行联动 ─────────────────────────

  /// 抽卡动画开始时隐藏末尾 [count] 张（新抽的卡总是追加在手牌末尾），
  /// 返回被隐藏的下标列表（飞行终点定位用）。
  List<int> concealTrailing(int count) {
    if (count <= 0 || _cards.isEmpty) return const [];
    _concealedAge = 0;
    final start = math.max(0, _cards.length - count);
    final indices = <int>[];
    for (var i = start; i < _cards.length; i++) {
      _concealed.add(i);
      _cards[i]
        ..concealed = true
        ..card.isVisible = false;
      _syncCardInput(_cards[i]);
      indices.add(i);
    }
    return indices;
  }

  /// 飞行卡落地：揭示对应手牌。
  void reveal(int index) {
    if (!_concealed.remove(index)) return;
    if (index >= 0 && index < _cards.length) {
      _cards[index]
        ..concealed = false
        ..card.isVisible = true;
      _syncCardInput(_cards[index]);
    }
  }

  /// 新对局/异常重置：揭示全部并清空隐藏记录。
  void revealAll() {
    _concealed.clear();
    for (final entry in _cards) {
      entry
        ..concealed = false
        ..card.isVisible = true;
      _syncCardInput(entry);
    }
  }

  /// 第 [index] 张卡的基准卡位矩形（屏幕坐标，不含上浮动效），
  /// 抽卡/发牌飞行的终点。
  Rect cardSlotRect(int index) {
    if (index < 0 || index >= _cards.length) {
      // 兜底：栏中央（理论上调用方按下标闭合，不会触达）。
      // 兜底位置保持双方镜像口径（屏底 -50 ↔ 屏顶 50）。
      return Rect.fromCenter(
        center: Offset(size.x / 2, isSelfSide ? size.y - 50 : 50),
        width: HandFanLayout.cardWidth,
        height: HandFanLayout.cardHeight,
      );
    }
    final c = _cards[index].baseCenter;
    return Rect.fromCenter(
      center: Offset(c.x, c.y),
      width: HandFanLayout.cardWidth,
      height: HandFanLayout.cardHeight,
    );
  }

  /// 选中卡的屏幕矩形（含选中上浮与放大），供 Flutter 操作菜单锚定。
  /// 无选中或下标越界时返回 null。
  Rect? selectedCardRect() {
    final index = _snap.selectedIndex;
    if (index == null || index < 0 || index >= _cards.length) return null;
    final card = _cards[index];
    final lifted = Offset(
      card.baseCenter.x + card.shuffleDx,
      card.baseCenter.y - HandFanLayout.activeLift,
    );
    return Rect.fromCenter(
      center: lifted,
      width: HandFanLayout.cardWidth * HandFanLayout.activeScale,
      height: HandFanLayout.cardHeight * HandFanLayout.activeScale,
    );
  }

  @override
  void renderTree(Canvas canvas) {
    // HUD 隐藏（等待室/猜拳阶段）时整栏不渲染、不接收事件。
    if (!barVisible) return;
    super.renderTree(canvas);
  }
}

/// 单张手牌的运动/显示状态；卡体本身是 [CardComponent]（只管画）。
class _HandCard {
  _HandCard({required this.index, required this.card});

  final int index;
  final CardComponent card;
  int code = 0;

  /// 扇形基准中心（栏局部坐标 = 屏幕坐标）。
  final Vector2 baseCenter = Vector2.zero();

  double shuffleDx = 0;
  double lift = 0;

  bool selected = false;
  bool highlighted = false;
  bool checked = false;
  bool dimmed = false;
  bool hovered = false;
  bool concealed = false;

  Effect? liftFx;
  Effect? scaleFx;

  void dispose() {
    liftFx?.removeFromParent();
    scaleFx?.removeFromParent();
    card.removeFromParent();
  }
}
