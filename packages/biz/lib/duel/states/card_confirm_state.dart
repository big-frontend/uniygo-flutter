/// 服务端要求展示的卡牌（MSG_CONFIRM_CARDS / MSG_CONFIRM_DECKTOP /
/// MSG_CONFIRM_EXTRATOP）。
///
/// 参考经典 ygopro C++ 桌面端行为：
/// - DECKTOP/EXTRATOP：卡片在卡组/额外原位偏移+旋转动画，自动结束。
/// - CONFIRM_CARDS：先高亮场上/手牌卡 (field_confirm, 1.5s auto)，
///   再弹窗展示卡组/额外多张卡 (panel_confirm, 用户点击关闭)。
/// 公开的卡组顶（MSG_DECK_TOP / MSG_TAG_SWAP 的 topCode）。
///
/// 从 `DuelBoardState` 搬来：卡组顶是一张「被公开给你看的卡」，
/// 与确认/展示同属披露语义，生命周期（洗切/抽卡/移动即失效）也由披露层管。
class DeckTopInfo {
  const DeckTopInfo({required this.code, this.isReversed = false});

  final int code;

  /// 是否里侧公开（`isReversed = true` 表示卡面朝下翻开展示）。
  final bool isReversed;

  @override
  bool operator ==(Object other) =>
      other is DeckTopInfo &&
      other.code == code &&
      other.isReversed == isReversed;

  @override
  int get hashCode => Object.hash(code, isReversed);

  @override
  String toString() => 'DeckTopInfo(code:$code reversed:$isReversed)';
}

/// 卡牌确认弹窗的内容（标题 + 卡号列表）。
class ConfirmPanel {
  final String title;
  final List<int> codes;

  const ConfirmPanel({required this.title, required this.codes});
}

const Object _undefined = Object();

/// 卡片确认状态：服务端要求「展示给玩家看」的确认，只展示、不回包，不可变快照。
///
/// 覆盖 MSG_CONFIRM_CARDS / MSG_CONFIRM_DECKTOP / MSG_CONFIRM_EXTRATOP
/// 的三种呈现：
/// - 场上/手牌高亮（confirmed*，1.5s 后自动消退）；
/// - 确认面板（confirmPanel，多张卡组/额外卡，用户点击关闭）；
/// - 卡组/额外顶部浮动预览（floatPreview*，按卡数计时自动关闭）。
///
/// 「只展示不回包」是与选择窗口（SelectState，必须作答回包）的
/// 本质区别：确认消息不阻塞对局，服务端不需要任何响应。
class CardConfirmState {
  const CardConfirmState({
    this.confirmPanel,
    this.floatPreviewCodes = const [],
    this.floatPreviewOwner = 0,
    this.floatPreviewIsExtra = false,
    this.floatPreviewIndex = 0,
    this.confirmedFieldSlotKeys = const {},
    this.confirmedHandSequences = const {},
    this.confirmedHandOwner = 0,
    this.deckTops = const {},
    this.revealedDeckPlayer,
    this.revealedDeckCards = const [],
    this.deckTopRevealTick = 0,
    this.deckTopRevealPlayer = 0,
    this.reverseDeckTick = 0,
    this.reverseDeckPlayer = 0,
  });

  /// MSG_CONFIRM_CARDS 多张卡组/额外卡的弹窗（panel_confirm）。
  final ConfirmPanel? confirmPanel;

  /// 卡组顶部 / 额外卡组顶部浮动预览的卡密列表。
  final List<int> floatPreviewCodes;
  final int floatPreviewOwner;
  final bool floatPreviewIsExtra;

  /// 浮动预览当前展示的卡下标（0 起始）。
  /// 计时唯一来源是 [CardConfirmNotifier.showFloatPreview]：
  /// 每卡一档（≤5 张 750ms/张，>5 张 200ms/张）逐卡 +1，
  /// 预览结束/清空时归零。UI 组件只渲染该值，不自己计时。
  final int floatPreviewIndex;

  /// field_confirm 阶段需要高亮的场上卡槽 key 集合。
  final Set<String> confirmedFieldSlotKeys;

  /// field_confirm 阶段需要高亮的手牌序列号集合。
  final Set<int> confirmedHandSequences;

  /// confirmedHandSequences 对应的玩家编号。
  ///
  /// 注意：这里存的是引擎 controller 原值（MSG 里的 player 字段），
  /// 不是「0=己方」的显示语义——消费方应与 myController 比较
  /// （tag 模式下 controller 与座位号的对应关系由对局状态维护）。
  final int confirmedHandOwner;

  /// 被公开的卡组顶，按**引擎玩家号**（0/1）索引。
  ///
  /// 存引擎编号而不是 self/opp：本层不读 board 的 myController，
  /// 谁是我方由消费方（3D 播放层）对照 board.myController 决定。
  final Map<int, DeckTopInfo> deckTops;

  /// MSG_REVERSE_DECK：整副卡组被翻开展示的内容（null = 当前没有翻开）。
  final int? revealedDeckPlayer;
  final List<int> revealedDeckCards;

  /// 卡组顶被公开（MSG_DECK_TOP）的翻开动效信号：确认层同时持有内容与
  /// 计数/触发方，播放层按 tick diff 播翻开脉冲。
  final int deckTopRevealTick;
  final int deckTopRevealPlayer;

  /// 整副卡组翻开展示（MSG_REVERSE_DECK）的动效信号。
  final int reverseDeckTick;
  final int reverseDeckPlayer;

  /// 是否处于 decktop/extratop 浮动预览阶段（区别于 field_confirm）。
  bool get isFloatPreview => floatPreviewCodes.isNotEmpty;

  CardConfirmState copyWith({
    Object? confirmPanel = _undefined,
    List<int>? floatPreviewCodes,
    int? floatPreviewOwner,
    bool? floatPreviewIsExtra,
    int? floatPreviewIndex,
    Set<String>? confirmedFieldSlotKeys,
    Set<int>? confirmedHandSequences,
    int? confirmedHandOwner,
    Map<int, DeckTopInfo>? deckTops,
    Object? revealedDeckPlayer = _undefined,
    List<int>? revealedDeckCards,
    int? deckTopRevealTick,
    int? deckTopRevealPlayer,
    int? reverseDeckTick,
    int? reverseDeckPlayer,
  }) {
    return CardConfirmState(
      confirmPanel: identical(confirmPanel, _undefined)
          ? this.confirmPanel
          : confirmPanel as ConfirmPanel?,
      floatPreviewCodes: floatPreviewCodes ?? this.floatPreviewCodes,
      floatPreviewOwner: floatPreviewOwner ?? this.floatPreviewOwner,
      floatPreviewIsExtra: floatPreviewIsExtra ?? this.floatPreviewIsExtra,
      floatPreviewIndex: floatPreviewIndex ?? this.floatPreviewIndex,
      confirmedFieldSlotKeys:
          confirmedFieldSlotKeys ?? this.confirmedFieldSlotKeys,
      confirmedHandSequences:
          confirmedHandSequences ?? this.confirmedHandSequences,
      confirmedHandOwner: confirmedHandOwner ?? this.confirmedHandOwner,
      deckTops: deckTops ?? this.deckTops,
      revealedDeckPlayer: identical(revealedDeckPlayer, _undefined)
          ? this.revealedDeckPlayer
          : revealedDeckPlayer as int?,
      revealedDeckCards: revealedDeckCards ?? this.revealedDeckCards,
      deckTopRevealTick: deckTopRevealTick ?? this.deckTopRevealTick,
      deckTopRevealPlayer: deckTopRevealPlayer ?? this.deckTopRevealPlayer,
      reverseDeckTick: reverseDeckTick ?? this.reverseDeckTick,
      reverseDeckPlayer: reverseDeckPlayer ?? this.reverseDeckPlayer,
    );
  }
}
