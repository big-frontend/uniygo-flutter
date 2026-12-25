import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter/material.dart';

import '../card/card_component.dart';
import 'hand_fan_card.dart';
import 'hand_fan_effects.dart';
import 'hand_fan_layout.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// 单侧手牌扇形组件（2D Flame 版）：己方底部 / 对方顶部各一个实例，
/// 挂在 camera.viewport（屏幕空间，卡尺寸不随场地相机缩放）。
///
/// 手牌栏直接持有 [CardComponent]（不再有单卡包装组件）：
/// - 按 [HandFanLayout] 扇形（凸弧 + 放射旋转 + 超宽重叠压缩）布设手牌；
/// - 外部状态差分更新（[applyState]），不销毁重建，保留卡图缓存与动效；
/// - 上浮/放大回弹、洗牌横向偏移、激活态底层发光；
/// - 主点击 / hover / 右键都收敛在 [CardComponent]（卡体自己判命中）；
///   本组件只负责 hover 互斥取最上层，以及把回调翻成手牌下标；
/// - 抽卡/发牌飞行期间的逐张隐藏与落地揭示（[concealTrailing]/[reveal]）；
/// - 向 widget 层提供选中卡的屏幕矩形（Flutter 操作菜单锚定，拉式查询）。
///
/// 本组件不持有/读取 `DuelFieldGame` 等其他组件：视口尺寸与安全区由外部
/// 经 [layoutFor] 推入，手牌显示状态经 [applyState] 推入，输入/关闭菜单
/// 由外部通过回调与 [contextMenuEnabled] 配置。
class HandFanComponent extends PositionComponent {
  HandFanComponent({required this.isSelfSide, this.contextMenuEnabled = false});

  /// 是否为己方（底部）手牌栏；false 为对方（顶部，不响应交互）。
  final bool isSelfSide;

  /// 点击手牌回调（index, code）；对方手牌栏为 null（不可交互）。
  void Function(int index, int code)? onCardTap;

  /// 右键（辅助点击）手牌回调（index, code）；对方手牌栏为 null。
  void Function(int index, int code)? onCardSecondaryTap;

  /// 长按手牌回调（index, code）：触屏端「按住预览大图」。
  void Function(int index, int code)? onCardLongPress;

  /// 是否允许右键打开操作菜单（外部配置）。
  final bool contextMenuEnabled;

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

  final List<HandFanCard> _cards = [];
  List<int> _codes = const [];
  bool _faceUp = false;
  int? _selectedIndex;
  Set<int> _highlightedIndices = const {};
  Set<int> _checkedIndices = const {};
  Map<int, int> _chainOrderByIndex = const {};
  Map<int, ChainFailure> _chainFailureByIndex = const {};
  int _lastShuffleTick = 0;

  /// 当前 hover 的卡（同一时间最多一张；重叠扇形取最上层）。
  HandFanCard? _hoveredCard;

  final HandFanEffects _effects = HandFanEffects();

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

  /// 手牌命中/悬浮区外扩：卡 64×90 + 24 后覆盖 112×138，
  /// 既保留扇形间隙可点，也保证 hover 上浮 22px 后指针不会掉出。
  static const double _cardHitPadding = 24;

  static const _cyan = DuelTheme.accent;
  static const _gold = DuelTheme.gold;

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
    double scale = 1.0,
  }) {
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final padding =
        (viewportHeight < 360 ? bottomPadding - 10 : bottomPadding) * s;
    final halfCard = HandFanLayout.cardHeight * s / 2;
    return isSelfSide
        ? viewportHeight - edgeInset - padding - halfCard
        : edgeInset + padding + halfCard;
  }

  /// 当前局部缩放系数（相对设计基准 64×90）。
  double get scaleAmount => _scale;

  /// 当前缩放下的单张手牌尺寸。
  Size get cardSize =>
      Size(HandFanLayout.cardWidth * _scale, HandFanLayout.cardHeight * _scale);

  /// 手牌栏的屏幕像素高度。
  double get visualBarHeight => barHeight * _scale;

  /// 当前手牌张数。
  int get cardCount => _cards.length;

  /// 某张手牌的卡体（测试 / 调试用）。
  @visibleForTesting
  CardComponent? cardOf(int index) =>
      index >= 0 && index < _cards.length ? _cards[index].card : null;

  Rect? _safeRect;
  double _scale = 1.0;

  /// 由外部在视口尺寸/安全区变化时调用：同步组件尺寸并重排。
  ///
  /// 组件不再反向读取游戏实例，[safeRect] 为空时按整块视口兜底
  ///（构造期/单测未提供布局参数）。[handScale] 由布局规格给出，
  /// 变化时按新尺寸重建卡体（卡图缓存保留在 loader 层，不重复解码）。
  void layoutFor({
    required Vector2 viewportSize,
    required Rect safeRect,
    double handScale = 1.0,
  }) {
    final nextScale = handScale.isFinite && handScale > 0 ? handScale : 1.0;
    if ((nextScale - _scale).abs() > 1e-4) {
      _scale = nextScale;
      _rebuildForScale();
    }
    scale = Vector2.all(1.0);
    size.setFrom(viewportSize);
    _safeRect = safeRect;
    _relayout();
  }

  /// 局部缩放变化后按新卡体尺寸重建手牌组件，并重新套用当前显示状态。
  void _rebuildForScale() {
    final hadCards = _cards.isNotEmpty;
    for (final entry in _cards) {
      entry.dispose();
    }
    _cards.clear();
    _hoveredCard = null;
    _concealed.clear();
    if (!hadCards) return;
    for (var i = 0; i < _codes.length; i++) {
      _cards.add(HandFanCard(index: i, card: _createCard(i)));
    }
    _syncEntries(animate: false);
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

  /// 由 Game 推入解析后的手牌显示状态：数量变化才增删卡，其余原地更新。
  ///
  /// 输入完全未变时直接返回，避免每次 Provider 刷新都遍历卡牌/重排；
  /// 手牌自身的隐藏/揭示、hover 动画等本地状态不受影响。
  void applyState({
    required List<int> codes,
    required bool faceUp,
    required int? selectedIndex,
    required Set<int> highlightedIndices,
    required Set<int> checkedIndices,
    required Map<int, int> chainOrderByIndex,
    Map<int, ChainFailure> chainFailureByIndex = const {},
    required int shuffleTick,
  }) {
    if (listEquals(_codes, codes) &&
        _faceUp == faceUp &&
        _selectedIndex == selectedIndex &&
        setEquals(_highlightedIndices, highlightedIndices) &&
        setEquals(_checkedIndices, checkedIndices) &&
        mapEquals(_chainOrderByIndex, chainOrderByIndex) &&
        mapEquals(_chainFailureByIndex, chainFailureByIndex) &&
        _lastShuffleTick == shuffleTick) {
      return;
    }
    _codes = List<int>.of(codes);
    _faceUp = faceUp;
    _selectedIndex = selectedIndex;
    _highlightedIndices = Set<int>.of(highlightedIndices);
    _checkedIndices = Set<int>.of(checkedIndices);
    _chainOrderByIndex = Map<int, int>.of(chainOrderByIndex);
    _chainFailureByIndex = Map<int, ChainFailure>.of(chainFailureByIndex);

    // 张数对齐：多退少补（抽/丢/回收都会改变张数）。
    while (_cards.length < codes.length) {
      final index = _cards.length;
      _cards.add(HandFanCard(index: index, card: _createCard(index)));
    }
    while (_cards.length > codes.length) {
      final entry = _cards.removeLast();
      _concealed.remove(entry.index);
      if (identical(_hoveredCard, entry)) _hoveredCard = null;
      entry.dispose();
    }
    _syncEntries(animate: true);
    // 洗牌信号：变化且张数稳定（张数也变了说明是抽/丢引发的快照，
    // 原 Flutter 版同样以 tick 为准）时播放一次洗牌动效。
    if (shuffleTick != _lastShuffleTick) {
      _lastShuffleTick = shuffleTick;
      _startShuffle();
    }
    _relayout();
  }

  /// 按当前显示状态同步每张卡（尺寸/选中/高亮/连锁/输入）。
  void _syncEntries({required bool animate}) {
    for (var i = 0; i < _cards.length; i++) {
      final entry = _cards[i];
      final code = i < _codes.length ? _codes[i] : 0;
      final stateChanged =
          entry.selected != (_selectedIndex == i) ||
          entry.highlighted != _highlightedIndices.contains(i) ||
          entry.checked != _checkedIndices.contains(i);
      entry
        ..code = code
        ..selected = _selectedIndex == i
        ..highlighted = _highlightedIndices.contains(i)
        ..checked = _checkedIndices.contains(i)
        ..dimmed =
            _highlightedIndices.isNotEmpty && !_highlightedIndices.contains(i)
        ..concealed = _concealed.contains(i);
      entry.card
        ..priority = i
        ..isVisible = !entry.concealed
        // Tag 换人后的队友手牌可能只有数量，未知卡必须显示卡背。
        ..setFace(code: entry.code, faceDown: !_faceUp || entry.code <= 0)
        ..chainSequence = _chainOrderByIndex[i]
        ..chainFailure = _chainFailureByIndex[i];
      if (animate && stateChanged) _animateState(entry);
      _syncCardStyle(entry);
      _syncCardInput(entry);
    }
  }

  CardComponent _createCard(int index) {
    // 直接复用 CardComponent：位置/旋转/缩放都以卡中心为轴。
    // 手牌局部缩放直接落到卡体尺寸（动效里的 ScaleEffect 占用 card.scale）。
    final s = _scale;
    final card =
        CardComponent(
            width: HandFanLayout.cardWidth * s,
            height: HandFanLayout.cardHeight * s,
            radius: 5 * s,
            anchor: Anchor.center,
          )
          ..priority = index
          ..glowRenderedByParent = true
          ..hitPaddingX = _cardHitPadding * s
          ..hitPaddingY = _cardHitPadding * s;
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
    final safeRect = _safeRect ?? Rect.fromLTWH(0, 0, size.x, size.y);
    final geometry = HandBarViewportGeometry.resolve(
      viewport: Size(size.x, size.y),
      safeRect: safeRect,
    );
    // 手牌可覆盖名牌，不为临时浮层压缩牌间距。只在触及安全边界时偏移。
    final s = _scale;
    final left = safeRect.left + 8;
    final right = safeRect.right - 8;
    final layout = HandFanLayout(
      count: _cards.length,
      maxWidth: geometry.maxWidth,
      // 对方手牌栏镜像排布（右→左），使新抽卡（trailing 下标）落在
      // 对方手牌左端，与对方左侧卡组飞入方向一致。
      mirrored: !isSelfSide,
      scale: s,
    );
    final half = layout.totalWidth / 2;
    final center = right - left >= layout.totalWidth
        ? (size.x / 2).clamp(left + half, right - half)
        : (left + right) / 2;
    // 双方手牌关于屏幕水平中线严格镜像：己方底对齐贴屏底
    //（让开 Home 指示条安全区），对方贴屏顶且间距一致；
    // 凸弧各自朝向场地中心（己方向上、对方向下），倾斜角倒影。
    final baseLineY = baseLineYFor(
      isSelfSide: isSelfSide,
      viewportHeight: size.y,
      edgeInset: isSelfSide ? geometry.edgeInset : safeRect.top,
      scale: s,
    );
    for (var i = 0; i < _cards.length; i++) {
      final entry = _cards[i];
      entry.baseCenter.setValues(
        center + layout.centerDx(i),
        baseLineY + layout.centerAt(i).dy,
      );
      entry.card.angle = layout.angleAt(i);
      _syncPosition(entry);
    }
  }

  /// 合成卡的位置：扇形基准 + 洗牌偏移 - 上浮。
  void _syncPosition(HandFanCard entry) {
    entry.card.position.setFrom(entry.baseCenter);
    entry.card.position.x += entry.shuffleDx;
    entry.card.position.y -= entry.lift;
  }

  void _syncCardStyle(HandFanCard entry) {
    final active = entry.selected || entry.hovered;
    final lit = active || entry.highlighted || entry.checked;
    entry.card
      ..setBorder(color: lit ? _cyan : _gold, width: entry.checked ? 2.5 : 1.5)
      ..dimmed = entry.dimmed
      ..glowColor = lit
          ? _cyan.withValues(alpha: entry.checked ? 0.9 : 0.7)
          : Colors.black.withValues(alpha: 0.7);
  }

  bool _isEntryInteractive(HandFanCard entry) =>
      barVisible && isSelfSide && !entry.concealed && onCardTap != null;

  /// 把主点击/hover/右键监听写给卡体（null = 该输入不归本卡）。
  void _syncCardInput(HandFanCard entry) {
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
              if (!contextMenuEnabled) return;
              onCardSecondaryTap?.call(entry.index, entry.code);
            }
          : null
      ..onLongPress =
          barVisible &&
              isSelfSide &&
              !entry.concealed &&
              onCardLongPress != null
          ? () => onCardLongPress?.call(entry.index, entry.code)
          : null;
  }

  /// 上浮/放大动效：从当前值起播，中途反向不跳变（实现见 [HandFanEffects]）。
  void _animateState(HandFanCard entry) {
    _syncCardStyle(entry);
    _effects.animateState(entry, () => _syncPosition(entry), scale: _scale);
  }

  /// 洗牌动效：每卡随机横向偏移（实现见 [HandFanEffects]）。
  void _startShuffle() {
    _effects.startShuffle(
      _cards,
      parent: this,
      syncPosition: _syncPosition,
      scale: _scale,
    );
  }

  /// 外部事件（如 MSG_TAG_SWAP）直接触发一次手牌扇形洗切抖动。
  void playShuffle() => _startShuffle();

  // ───────────────────────── 交互 ─────────────────────────

  /// hover 状态变化后重算「最上层 hover 卡」。
  ///
  /// 重叠手牌可能同时 isHovered；上浮动效只允许一张卡，取渲染在最上层
  /// （下标最大）的那张。卡片自己判 hover，栏只做互斥收口。
  void _refreshHoveredCard() {
    HandFanCard? target;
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
    final cardW = HandFanLayout.cardWidth * _scale;
    final cardH = HandFanLayout.cardHeight * _scale;
    if (index < 0 || index >= _cards.length) {
      // 兜底：栏中央（理论上调用方按下标闭合，不会触达）。
      // 兜底位置保持双方镜像口径（屏底 ↔ 屏顶）。
      final fallbackY = baseLineYFor(
        isSelfSide: isSelfSide,
        viewportHeight: size.y,
        edgeInset: 0,
        scale: _scale,
      );
      return Rect.fromCenter(
        center: Offset(size.x / 2, fallbackY),
        width: cardW,
        height: cardH,
      );
    }
    final c = _cards[index].baseCenter;
    return Rect.fromCenter(
      center: Offset(c.x, c.y),
      width: cardW,
      height: cardH,
    );
  }

  /// 选中卡的屏幕矩形（含选中上浮与放大），供 Flutter 操作菜单锚定。
  /// 无选中或下标越界时返回 null。
  Rect? selectedCardRect() => cardRect(_selectedIndex);

  /// 第 [index] 张卡的屏幕矩形（与选中态同一口径：含上浮/洗牌偏移与放大）。
  ///
  /// 供菜单**按显式下标**锚定：只读游戏侧缓存的 _selectedIndex 会慢一拍
  /// （菜单已切到新卡、游戏状态还没刷新时，会锚到上一张卡的位置）。
  Rect? cardRect(int? index) {
    if (index == null || index < 0 || index >= _cards.length) return null;
    final card = _cards[index];
    final lifted = Offset(
      card.baseCenter.x + card.shuffleDx,
      card.baseCenter.y - HandFanLayout.activeLift * _scale,
    );
    return Rect.fromCenter(
      center: lifted,
      width: HandFanLayout.cardWidth * _scale * HandFanLayout.activeScale,
      height: HandFanLayout.cardHeight * _scale * HandFanLayout.activeScale,
    );
  }

  @override
  void render(Canvas canvas) {
    // 所有柔光先于任何卡面绘制；暗色选卡遮罩仍由各卡前景独立处理。
    //
    // 父级在屏幕坐标里统一绘制：卡的位姿（当前位置/扇形角/选中缩放）必须
    // 体现在发光里——之前直接画在 HandFanComponent 原点，发光整体错位到
    // 屏幕左上角，手牌下方只剩零散残留的「残影」。
    for (final entry in _cards) {
      final card = entry.card;
      if (!card.isMounted || !card.isVisible) continue;
      // card.transform 与卡体渲染同口径（position=卡心 / angle=扇形角 /
      // scale=选中放大），前景层据此在父级坐标系里画出同位置的柔光。
      card.renderOuterGlow(canvas, worldTransform: card.transform);
    }
  }

  @override
  void renderTree(Canvas canvas) {
    // HUD 隐藏（等待室/猜拳阶段）时整栏不渲染、不接收事件。
    if (!barVisible) return;
    super.renderTree(canvas);
  }
}
