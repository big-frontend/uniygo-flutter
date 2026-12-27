// duel_room1 2D 场地调试预览页：不连服务器，直接摆 mock 场卡 + 手牌，
// 并通过预览领域状态 / 场景接口触发各种表现层演出。
//
// 用途：1) 无服务器验收 2D 场地渲染（手牌栏 / 工具条 / 角标 / 特效）；
// 2) 与 3D 预览页（duel_3d_preview_page.dart）对齐调试项，方便两边对照。
//
// 分组（对齐 3D 预览页）：
// - 卡片转场 / 决斗事件：抽牌、送墓、回卡组、回额外、到手牌、到除外、
//   到怪兽/魔陷/场地/额外怪兽区（MSG_MOVE 飞牌），阶段/回合/倒计时，
//   位置变更、区域禁用、对象/装备关系、交换、墓地换牌、Tag 换人、Match Kill
// - 可召唤 / 可发动提醒：手牌高亮、场上可选、可发动红点、放置目标
// - 连锁：CL 入链、结算、完成、无效、封印、结束、清空
// - 卡面显示信息：攻守修正、星级、阶级、连接、灵摆刻度、指示物、素材、禁用
// - 效果：9 种召唤特效 + 攻击光束（battlePresentation）+ 4 种 LP 变化
// - 弹窗：确认面板、卡组顶浮动、整副翻开、清题、提醒条
// - 随机判定：硬币 / 骰子 / 随机选中 / 清空
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/card_confirm_state.dart';
import 'package:biz/duel/states/duel_attack_state.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_notice.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'dart:async';

import 'package:biz/duel/states/duel_shuffle_state.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/playmat_anchor_data.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:duel_room1/widgets/duel_tools/duel_room_tools.dart';
import 'package:biz/widgets/notice_toast.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:duel_room1/duel_room_layout.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:duel_room1/field/duel_field_page.dart' show fieldHudAnchorForLayout;
import 'package:duel_room1/field/duel_select_prompt.dart';
import 'package:duel_room1/field/widgets/confirm/duel_confirm_dialog.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE,
        CardLocation,
        MsgAnnounceCard,
        DuelPhase,
        MsgRandomSelected,
        MsgTossCoin,
        MsgTossDice,
        PlayerInfo;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 2D 场地调试预览页（duel_room1）。
class _PreviewDuelFieldGame extends DuelFieldGame
    with DuelFieldPreviewMixin {
  _PreviewDuelFieldGame() : super(listenProviders: false);
}

class Duel1PreviewPage extends ConsumerStatefulWidget {
  const Duel1PreviewPage({super.key});

  @override
  ConsumerState<Duel1PreviewPage> createState() => _Duel1PreviewPageState();
}

class _Duel1PreviewPageState extends ConsumerState<Duel1PreviewPage> {
  final _gameWidgetKey =
      GlobalKey<RiverpodAwareGameWidgetState<_PreviewDuelFieldGame>>();
  late final _PreviewDuelFieldGame _game;

  // 一些有代表性的卡号（青眼白龙/黑魔导/电子龙/黑魔术少女等）。
  static const _demoCodes = [89631139, 46986414, 70095154, 70781052, 23995346];

  // 表示形式位标志（与 duelink POS_* 一致）：表侧攻击 / 表侧守备 / 里侧守备。
  static const _posAtk = 0x1;
  static const _posDef = 0x4;
  static const _posSet = 0x8;

  // 区域位标志（与 duelink LOCATION_* 一致）。
  static const _zoneMonster = CARD_ZONE_MZONE;
  static const _zoneSpellTrap = CARD_ZONE_SZONE;

  // 场上卡（key = controller_zone_sequence）。
  // 0_4_0 青眼白龙（攻 3000/守 2500）；0_4_1 黑魔导（守备/3 指示物）；
  // 0_4_2 电子龙（攻 2500 修正自 2100）；0_4_4 灵摆（刻 3/5）；
  // 0_4_5 超量（阶 4/素材 2，位于 EMZ）；0_4_6 连接（LINK 1 位于 EMZ）；
  // 0_8_0 表侧魔陷；0_8_1 盖卡魔陷；0_8_5 场地魔法；1_* 对方镜像。
  static const _fieldCards = <String, FieldCard>{
    '0_4_0': FieldCard(
      code: 89631139,
      controller: 0,
      zone: _zoneMonster,
      sequence: 0,
      position: _posAtk,
      level: 8,
      attack: 3000,
      defense: 2500,
      name: '青眼白龙',
    ),
    '0_4_1': FieldCard(
      code: 46986414,
      controller: 0,
      zone: _zoneMonster,
      sequence: 1,
      position: _posDef,
      level: 7,
      attack: 2500,
      defense: 2100,
      counters: {0x1: 3},
      name: '黑魔导',
    ),
    '0_4_2': FieldCard(
      code: 70095154,
      controller: 0,
      zone: _zoneMonster,
      sequence: 2,
      position: _posAtk,
      level: 5,
      attack: 2500,
      baseAttack: 2100,
      defense: 1600,
      baseDefense: 1600,
      name: '电子龙',
    ),
    '0_4_4': FieldCard(
      code: 16178681,
      controller: 0,
      zone: _zoneMonster,
      sequence: 4,
      position: _posAtk,
      level: 7,
      attack: 2100,
      defense: 2400,
      lscale: 3,
      rscale: 5,
      name: '灵摆怪兽',
    ),
    '0_4_5': FieldCard(
      code: 84013237,
      controller: 0,
      zone: _zoneMonster,
      sequence: 5,
      position: _posAtk,
      rank: 4,
      attack: 2500,
      defense: 2000,
      overlayCount: 2,
      name: 'No.39 希望皇霍普',
    ),
    '0_4_6': FieldCard(
      code: 41739381,
      controller: 0,
      zone: _zoneMonster,
      sequence: 6,
      position: _posAtk,
      link: 1,
      attack: 500,
      defense: 0,
      name: '连接怪兽',
    ),
    '0_8_0': FieldCard(
      code: 70781052,
      controller: 0,
      zone: _zoneSpellTrap,
      sequence: 0,
      position: _posAtk,
      name: '黑魔术帷幕',
    ),
    '0_8_1': FieldCard(
      code: 16178681,
      controller: 0,
      zone: _zoneSpellTrap,
      sequence: 1,
      position: _posSet,
      name: '盖卡',
    ),
    '0_8_5': FieldCard(
      code: 46986414,
      controller: 0,
      zone: _zoneSpellTrap,
      sequence: 5,
      position: _posAtk,
      name: '场地魔法',
    ),
    '1_4_0': FieldCard(
      code: 23995346,
      controller: 1,
      zone: _zoneMonster,
      sequence: 0,
      position: _posAtk,
      level: 6,
      attack: 2500,
      defense: 2100,
      name: '黑魔术少女',
    ),
    '1_4_2': FieldCard(
      code: 89631139,
      controller: 1,
      zone: _zoneMonster,
      sequence: 2,
      position: _posDef,
      level: 8,
      attack: 3000,
      baseAttack: 3000,
      defense: 2000,
      baseDefense: 2500,
      name: '青眼白龙',
    ),
    '1_8_0': FieldCard(
      code: 70444161,
      controller: 1,
      zone: _zoneSpellTrap,
      sequence: 0,
      position: _posSet,
      name: '盖卡',
    ),
  };

  // 己方手牌（明牌展示卡图）：20 张满载，验收极限张数下的手牌扇形布局。
  static const _selfHandCodes = [
    89631139,
    46986414,
    70095154,
    70781052,
    23995346,
    89631139,
    46986414,
    70095154,
    70781052,
    23995346,
    89631139,
    46986414,
    70095154,
    70781052,
    23995346,
    89631139,
    46986414,
    70095154,
    70781052,
    23995346,
  ];

  // 对方手牌（卡背，codes 为 0 占位，长度即张数）。
  static const _oppHandCodes = [0, 0, 0, 0];

  /// 当前场上卡（「重置」会恢复成 [_fieldCards]）。
  Map<String, FieldCard> _fieldCardsNow = Map.of(_fieldCards);

  /// 当前数值：LP / 阶段 / 回合 / 计时，供 LP 伤害、阶段推进等调试项使用。
  int _selfLp = 8000;
  int _oppLp = 8000;
  DuelPhase _phase = DuelPhase.m1;
  int _turnCount = 3;
  int _selfTimeLeft = 240;
  int _oppTimeLeft = 240;

  /// 各区域内容（墓/除外/额外的卡码列表，供区域预览与多卡浏览使用）。
  final List<int> _selfGrave = [89631139, 46986414];
  final List<int> _oppGrave = [70095154];
  final List<int> _selfRemoved = [70781052];
  final List<int> _oppRemoved = <int>[];
  final List<int> _selfExtra = [23995346, 84013237];
  final List<int> _oppExtra = [23995346];

  /// 表现层事件 tick：自增即触发一次播放。
  int _summonTick = 0;
  int _lpTick = 0;
  int _moveTick = 0;
  int _swapTick = 0;
  int _graveSwapTick = 0;
  int _tagSwapTick = 0;
  int _matchKillTick = 0;
  int _attackEventId = 0;
  int _relationTick = 0;
  int _deckTopRevealTick = 0;
  int _reverseDeckTick = 0;
  int _selfHandShuffleTick = 0;
  int _oppHandShuffleTick = 0;
  int _drawTick = 0;

  /// 一次性事件（提交后留在状态里，下一次提交替换成新实例）。
  SummonEffectEvent? _summonEvent;
  LpChangeEvent? _lpEvent;
  CardMoveEvent? _moveEvent;
  DrawAnimationEvent? _drawEvent;
  BattlePresentation? _battle;
  DuelRelationEvent? _relationEvent;

  /// 持久关系：成为对象/取对象/装备（FieldRelationOverlay 的环与连线）。
  Set<String> _effectTargets = const {};
  Set<DuelCardLink> _cardLinks = <DuelCardLink>{};
  int _linkCycle = 0;

  /// 连锁调试：默认空。每项 = 一个连锁环（槽位 key → 序号由 buildChainOrderMaps
  /// 按顺序生成；negated / disabled 决定卡面 BAN 覆盖层）。
  final List<ChainLink> _chainLinks = [];
  bool _solving = false;
  bool _chainSealedDemo = false;

  /// 洗切表现：各牌堆的洗切次数（反向映射到 DuelShuffleState 的 tick）。
  int _deckShuffle = 0;
  int _extraShuffle = 0;
  int _shufflePlayer = 0;
  bool _dealShuffle = false; // 盖放卡换位

  /// 我方/对方上一张被「换位」的卡槽与「盖放换位」卡槽（供 relation 关系层脉冲）。
  static const _setShuffleSlots = <CardLocation>[
    CardLocation(controller: 0, location: CARD_ZONE_SZONE, sequence: 1),
    CardLocation(controller: 0, location: CARD_ZONE_SZONE, sequence: 2),
    CardLocation(controller: 0, location: CARD_ZONE_SZONE, sequence: 3),
  ];

  /// 手牌洗切后顺序是否已换（触发手牌栏重排）。
  bool _handReversed = false;

  /// 可发动红点：模拟「我方有多张可发动卡」。
  bool _activatableOn = false;

  /// 切换里侧/表侧（POS_CHANGE）。
  bool _fieldFaceDownDemo = false;

  /// 切换额外怪兽区显示（EMZ 卡已常驻，这里做全场的整卡更新演示）。
  bool _hideEmz = false;

  /// 抉择的展示：0 无 / 1 单选卡 / 2 是/否 / 3 位置。
  int _selectDemo = 0;

  /// 弹层共用的独立 Provider 容器（DuelSelectPrompt / DuelConfirmDialog /
  /// NoticeToast 读写的 selectProvider、cardConfirmProvider 都落在这里），
  /// 不依赖外层页面的 ProviderScope，也不与嵌套的游戏 ProviderScope 混用。
  late final ProviderContainer _promptContainerRef = ProviderContainer();

  /// 场地锚点（卡槽/轨道屏幕矩形）：由 game.onAnchorsChanged 回传，
  /// 供 DuelConfirmDialog 的 slotRectOf 定位浮动卡。
  PlaymatAnchorData? _anchors;

  /// 非阻塞提醒（NoticeToast）：none / info / success / warning / danger 轮换。
  DuelNotice? _notice;
  int _noticeId = 0;
  int _noticeCycle = 0;
  Timer? _noticeTimer;

  /// 状态栏是否已提交过首次状态（保证 onLoad 完成后才落地）。
  bool _booted = false;

  @override
  void initState() {
    super.initState();
    _game = _PreviewDuelFieldGame()
      ..setHandBarsVisible(true)
      ..setFieldVisible(true)
      ..onAnchorsChanged = _handleAnchors;
    _game.loaded.then((_) {
      if (!mounted) return;
      _booted = true;
      _applyState();
    });
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _promptContainerRef.dispose();
    super.dispose();
  }

  void _handleAnchors(PlaymatAnchorData anchors) {
    if (_anchors?.signature == anchors.signature) return;
    _anchors = anchors;
    if (!mounted) return;
    // 锚点可能在 build/布局阶段（setLayoutSpec → emitAnchors）回传，
    // 与正式页一致推迟到帧后刷新，避免 build 期间 setState。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _showNotice(DuelNoticeKind kind) {
    _noticeTimer?.cancel();
    _noticeCycle = (_noticeCycle + 1) % 4;
    final texts = switch (kind) {
      DuelNoticeKind.info => '提醒：演示信息提示（info）',
      DuelNoticeKind.success => '提醒：处理成功（success）',
      DuelNoticeKind.warning => '提醒：错过了发动时点（warning）',
      DuelNoticeKind.danger => '提醒：连锁已被无效（danger）',
    };
    _commit(() => _notice = DuelNotice(id: ++_noticeId, text: texts, kind: kind));
    _noticeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) _commit(() => _notice = null);
    });
  }

  void _cycleNotice() {
    _showNotice(DuelNoticeKind.values[_noticeCycle]);
  }

  /// 把当前全部调试状态提交给游戏场景。
  void _applyState() {
    if (!_booted) return;
    // 弹层容器里的 duelBoardProvider 与预览状态同源：DuelSelectPrompt 的
    // 模式判定（inline/modal）与选项回查都依赖它。
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _promptContainerRef.read(duelBoardProvider.notifier).state =
        _buildBoard();
    _game.applyPreviewState(
      board: _buildBoard(),
      attack: _buildAttack(),
      status: _buildStatus(),
      lp: _buildLp(),
      shuffle: _buildShuffle(),
      chain: _buildChain(),
      confirm: _buildConfirm(),
      activatableZoneKeys: _activatableOn ? _activatableKeys : const {},
      drawEvent: _drawEvent,
      selfHandShuffleTick: _selfHandShuffleTick,
      oppHandShuffleTick: _oppHandShuffleTick,
      selectedFieldKeys: const {},
      selectableFieldKeys: _selectableFieldKeys(),
      placeTargetFieldKeys: _placeTargetKeys(),
      selectableHandSequences: _selectableHandSeqs(),
      selectedHandSequences: const {},
      selectedHandSequence: null,
    );
  }

  static const _activatableKeys = {
    'self_field',
    'self_st_0',
    'self_st_1',
    'self_st_2',
    'self_st_3',
    'self_st_4',
    'self_grave',
    'self_removed',
  };

  Set<String> _selectableFieldKeys() => _selectDemo == 1
      ? const {'0_4_0', '0_4_1', '0_4_2'}
      : const {};

  Set<String> _placeTargetKeys() => _selectDemo == 3
      ? const {'0_4_3', '0_4_4', '0_4_5', '0_8_2', '0_8_3', '0_8_4'}
      : const {};

  Set<int> _selectableHandSeqs() => _selectDemo == 1
      ? const {0, 1, 2}
      : const {};

  List<int> _handCodes() => _handReversed
      ? _selfHandCodes.reversed.toList()
      : _selfHandCodes;

  /// setState + 提交状态（保证 UI 文案（LP / 星级等）同步刷新）。
  void _commit([VoidCallback? mutate]) {
    if (mutate != null) setState(mutate);
    _applyState();
  }

  DuelBoardState _buildBoard() => DuelBoardState(
    fieldCards: Map.of(_fieldCardsNow),
    myController: 0,
    selfDeck: 34,
    oppDeck: 35,
    selfExtra: _selfExtra.length,
    selfGrave: _selfGrave.length,
    selfRemoved: _selfRemoved.length,
    oppExtra: _oppExtra.length,
    oppGrave: _oppGrave.length,
    oppRemoved: _oppRemoved.length,
    selfHand: _handCodes(),
    opponentHand: _oppHandCodes,
    selfGraveCodes: List.of(_selfGrave),
    opponentGraveCodes: List.of(_oppGrave),
    selfRemovedCodes: List.of(_selfRemoved),
    opponentRemovedCodes: List.of(_oppRemoved),
    selfExtraCodes: List.of(_selfExtra),
    opponentExtraCodes: List.of(_oppExtra),
    cardMoveTick: _moveTick,
    cardMoveEvent: _moveEvent,
    summonEffectTick: _summonTick,
    summonEffectEvent: _summonEvent,
    drawAnimationTick: _drawTick,
    drawAnimationEvent: _drawEvent,
    swapTick: _swapTick,
    graveDeckSwapTick: _graveSwapTick,
    graveDeckSwapPlayer: 0,
    effectTargetKeys: _effectTargets,
    cardLinks: _cardLinks,
    relationEvent: _relationEvent,
    relationTick: _relationTick,
    aiNameTick: 0,
    aiName: '',
    sibylNameTick: 0,
    sibylSelfName: '',
    sibylOppName: '',
  );

  DuelAttackState _buildAttack() => DuelAttackState(
    attackEventId: _attackEventId,
    battlePresentation: _battle,
    lastAttackFrom: _battle?.attackerZoneKey,
    lastAttackTo: _battle?.defenderZoneKey,
  );

  DuelStatusState _buildStatus() => DuelStatusState(
    phase: _phase,
    turnCount: _turnCount,
    currentPlayer: 0,
    selfTimeLeft: _selfTimeLeft,
    opponentTimeLeft: _oppTimeLeft,
    players: const [
      PlayerInfo(name: '青眼 (我)', pos: 0),
      PlayerInfo(name: '黑魔导 (对手)', pos: 1),
    ],
    tagSwapTick: _tagSwapTick,
    tagSwapPlayer: 0,
    matchKillTick: _matchKillTick,
    matchKillValue: _matchKillTick > 0 ? 1 : 0,
  );

  DuelLpState _buildLp() => DuelLpState(
    selfLp: _selfLp,
    opponentLp: _oppLp,
    lpChangeTick: _lpTick,
    lpChangeEvent: _lpEvent,
    inDamageStep: _inDamageStep,
  );

  bool _inDamageStep = false;

  DuelShuffleState _buildShuffle() => DuelShuffleState(
    deckShuffleCount: _deckShuffle,
    deckShufflePlayer: _shufflePlayer,
    selfDeckShuffleTick: _shufflePlayer == 0 ? _deckShuffle : 0,
    oppDeckShuffleTick: _shufflePlayer == 1 ? _deckShuffle : 0,
    extraShuffleCount: _extraShuffle,
    extraShufflePlayer: _shufflePlayer,
    selfExtraShuffleTick: _shufflePlayer == 0 ? _extraShuffle : 0,
    oppExtraShuffleTick: _shufflePlayer == 1 ? _extraShuffle : 0,
    handShuffleCount: _handReversed ? 1 : 0,
    handShufflePlayer: _shufflePlayer,
    setCardShuffleCount: _dealShuffle ? 1 : 0,
    setCardShuffleFrom: _dealShuffle ? _setShuffleSlots : const [],
    setCardShuffleOverlay: const [],
  );

  DuelChainState _buildChain() => DuelChainState(
    chains: List.of(_chainLinks),
    chainSealed: _chainSealedDemo,
    solvingIndex: _solving && _chainLinks.isNotEmpty
        ? _chainLinks.length - 1
        : null,
  );

  CardConfirmState _buildConfirm() => CardConfirmState(
    deckTops: _deckTopRevealTick > 0
        ? <int, DeckTopInfo>{0: const DeckTopInfo(code: 89631139)}
        : const {},
    deckTopRevealTick: _deckTopRevealTick,
    deckTopRevealPlayer: 0,
    revealedDeckPlayer: _reverseDeckTick > 0 ? 0 : null,
    revealedDeckCards: _reverseDeckTick > 0 ? _selfHandCodes.sublist(0, 5) : const [],
    reverseDeckTick: _reverseDeckTick,
    reverseDeckPlayer: 0,
  );

  // ───────────────────────── 调试动作：卡面角标 / 数值 ─────────────────────────

  /// 改一张场上卡（不存在时不管）。
  void _editCard(String key, FieldCard Function(FieldCard card) edit) {
    final existing = _fieldCardsNow[key];
    if (existing == null) return;
    _commit(() => _fieldCardsNow[key] = edit(existing));
  }

  /// 攻守修正：给青眼白龙（0_4_0）循环 原始 → +修正（↑）→ 负修正（↓）。
  void _cycleAtkMod() {
    _editCard('0_4_0', (c) {
      final atk = c.attack ?? 0;
      if (c.baseAttack == null || atk == 3000) {
        return c.copyWith(attack: 4500, baseAttack: 3000);
      }
      if (atk == 4500) {
        return c.copyWith(attack: 1000, baseAttack: 3000);
      }
      return c.copyWith(attack: 3000, baseAttack: 3000);
    });
  }

  /// 守备修正：黑魔导（0_4_1）2100 → 3000（↑）→ 1200（↓）。
  void _cycleDefMod() {
    _editCard('0_4_1', (c) {
      final def = c.defense ?? 0;
      if (c.baseDefense == null || def == 2100) {
        return c.copyWith(defense: 3000, baseDefense: 2100);
      }
      if (def == 3000) {
        return c.copyWith(defense: 1200, baseDefense: 2100);
      }
      return c.copyWith(defense: 2100, baseDefense: 2100);
    });
  }

  void _addCounter() {
    _editCard(
      '0_4_1',
      (c) => c.copyWith(
        counters: {...c.counters, 0x1: (c.counters[0x1] ?? 0) + 1},
      ),
    );
  }

  void _removeCounter() {
    _editCard('0_4_1', (c) {
      final next = Map<int, int>.of(c.counters);
      final count = (next[0x1] ?? 0) - 1;
      if (count > 0) {
        next[0x1] = count;
      } else {
        next.remove(0x1);
      }
      return c.copyWith(counters: next);
    });
  }

  void _cycleOverlay() {
    _editCard('0_4_5', (c) {
      final next = (c.overlayCount + 1) % 6;
      return c.copyWith(overlayCount: next);
    });
  }

  /// 星级循环：8 → 12 → 1 → 5 → 8（含两位数星级验收）。
  void _cycleLevel() {
    _editCard('0_4_0', (c) {
      final lv = c.level ?? 0;
      final next = switch (lv) { 8 => 12, 12 => 1, 1 => 5, _ => 8 };
      return c.copyWith(level: next);
    });
  }

  /// 阶级循环（额外怪兽区超量）：4 → 1 → 12 → 4。
  void _cycleRank() {
    _editCard('0_4_5', (c) {
      final r = c.rank ?? 0;
      final next = switch (r) { 4 => 1, 1 => 12, _ => 4 };
      return c.copyWith(rank: next);
    });
  }

  /// 连接值循环：1 → 2 → 3 → 4 → 1。
  void _cycleLink() {
    _editCard('0_4_6', (c) {
      final l = c.link ?? 0;
      final next = l >= 4 ? 1 : l + 1;
      return c.copyWith(link: next);
    });
  }

  /// 灵摆刻度循环（左/右同步 +1）：3/5 → 4/6 → 1/2 → 3/5。
  void _cyclePendulum() {
    _editCard('0_4_4', (c) {
      final l = c.lscale ?? 0;
      final next = switch (l) { 3 => 4, 4 => 1, _ => 3 };
      return c.copyWith(lscale: next, rscale: next + 2);
    });
  }

  /// 攻守缺失切换（验证无攻守时显示 `?`）。
  void _toggleAtkKnown() {
    _editCard(
      '0_4_0',
      (c) => c.copyWith(attack: c.attack == null ? 3000 : null),
    );
  }

  /// 禁用态切换（真实对局会走「区域禁用」；预览无该消息通道，仅做开关）。
  void _toggleDisabled() {
    _editCard('0_4_0', (c) => c.copyWith(disabled: !c.disabled));
  }

  /// 位置变更（POS_CHANGE）：0_4_0 表侧攻击 ↔ 里侧守备。
  void _togglePosChange() {
    _commit(() {
      _fieldFaceDownDemo = !_fieldFaceDownDemo;
    });
    _editCard(
      '0_4_0',
      (c) => c.copyWith(
        position: _fieldFaceDownDemo ? _posSet : _posAtk,
      ),
    );
  }

  /// 区域禁用（MSG_FIELD_DISABLED）：己方魔陷 0 号位开/关。
  void _toggleFieldDisabled() {
    _editCard(
      '0_8_0',
      (c) => c.copyWith(disabled: !c.disabled),
    );
  }

  /// 星级/阶级显示循环：给超量怪兽切「0_4_5」，给连接怪兽切「0_4_6」。
  void _cycleEmzForm() {
    _editCard('0_4_6', (c) {
      if (c.link == null) {
        return c.copyWith(link: 2, rank: null, level: null);
      }
      if (c.link == 2) return c.copyWith(link: null, rank: 3);
      return c.copyWith(link: 2, rank: null);
    });
  }

  // ───────────────────────── 调试动作：连锁 ─────────────────────────

  void _chainLink(int controller, int sequence, {int zone = _zoneSpellTrap}) {
    _commit(() {
      _chainLinks.add(
        ChainLink(
          code: controller == 0 ? 89631139 : 46986414,
          controller: controller,
          zone: zone,
          sequence: sequence,
        ),
      );
    });
  }

  void _chainSolving() => _commit(() => _solving = true);

  void _chainSolved() {
    _commit(() {
      _solving = false;
      if (_chainLinks.isNotEmpty) {
        _chainLinks[_chainLinks.length - 1] = _chainLinks.last.copyWith(
          solved: true,
        );
      }
    });
  }

  /// 无效：循环 无 → 发动无效 → 效果无效 → 无（作用于最后一环）。
  void _chainNegate() {
    _commit(() {
      if (_chainLinks.isEmpty) return;
      final last = _chainLinks.last;
      if (!last.negated && !last.disabled) {
        _chainLinks[_chainLinks.length - 1] = last.copyWith(negated: true);
      } else if (last.negated) {
        _chainLinks[_chainLinks.length - 1] = last.copyWith(
          negated: false,
          disabled: true,
        );
      } else {
        _chainLinks[_chainLinks.length - 1] = last.copyWith(disabled: false);
      }
    });
  }

  void _chainSeal() => _commit(() => _chainSealedDemo = !_chainSealedDemo);

  void _chainEnd() {
    _commit(() {
      _chainLinks.clear();
      _solving = false;
      _chainSealedDemo = false;
    });
  }

  // ───────────────────────── 调试动作：转场（飞牌） ─────────────────────────

  void _playMove(
    String label, {
    required int code,
    required int fromController,
    required int fromLocation,
    required int fromSequence,
    required int toController,
    required int toLocation,
    required int toSequence,
  }) {
    _commit(() {
      _moveTick++;
      _moveEvent = CardMoveEvent(
        id: _moveTick,
        code: code,
        fromController: fromController,
        fromLocation: fromLocation,
        fromSequence: fromSequence,
        toController: toController,
        toLocation: toLocation,
        toSequence: toSequence,
      );
    });
  }

  /// 抽牌（MSG_DRAW）：抽 1 张（手牌栏隐藏末尾卡 + 卡组飞牌）。
  void _playDraw() {
    _commit(() {
      _drawTick++;
      _drawEvent = DrawAnimationEvent(
        id: _drawTick,
        player: 0,
        codes: const [89631139],
        turnCount: _turnCount,
      );
    });
  }

  void _playDrawReveal() {
    _commit(() {
      _drawTick++;
      _drawEvent = DrawAnimationEvent(
        id: _drawTick,
        player: 1,
        codes: const [89631139],
        turnCount: _turnCount,
        revealCard: true,
      );
    });
  }

  /// 手牌洗切（重排手牌顺序）。
  void _handShuffle() {
    _commit(() {
      _handReversed = !_handReversed;
      if (_handReversed) {
        _selfHandShuffleTick++;
        _oppHandShuffleTick++;
      }
    });
  }

  // ───────────────────────── 调试动作：表现 / 效果 ─────────────────────────

  void _playSummon(SummonEffectType type) {
    final zoneKey = switch (type) {
      SummonEffectType.normal => '0_4_3',
      _ => '0_4_4',
    };
    final code = switch (type) {
      SummonEffectType.xyz => 84013237,
      SummonEffectType.synchro => 70781052,
      SummonEffectType.link => 41739381,
      _ => _demoCodes[2],
    };
    _commit(() {
      _summonTick++;
      _summonEvent = SummonEffectEvent(
        id: _summonTick,
        code: code,
        zoneKey: zoneKey,
        type: type,
      );
    });
  }

  /// 攻击表现（MSG_ATTACK）：青眼白龙 → 对方黑魔术少女（或直接攻击）。
  void _playAttack({bool direct = false}) {
    _commit(() {
      _attackEventId++;
      _inDamageStep = true;
      final attackerKey = '0_4_0';
      final defenderKey = direct ? null : '1_4_0';
      final atk = _fieldCardsNow[attackerKey];
      final def = defenderKey == null ? null : _fieldCardsNow[defenderKey];
      _battle = BattlePresentation(
        attackerZoneKey: attackerKey,
        defenderZoneKey: defenderKey,
        attackerName: atk?.name ?? '青眼白龙',
        defenderName: def?.name,
        attackerAttack: atk?.attack ?? 3000,
        attackerDefense: atk?.defense ?? 2500,
        attackerPosition: atk?.position,
        defenderAttack: def?.attack,
        defenderDefense: def?.defense,
        defenderPosition: def?.position,
      );
    });
  }

  /// 战斗结算（MSG_BATTLE）：给战斗表现补上结算后的数值。
  void _playBattleResolve() {
    final attacker = _fieldCardsNow['0_4_0'];
    final defender = _fieldCardsNow['1_4_0'];
    if (_battle == null) return;
    _commit(() {
      _battle = _battle!.copyWith(
        attackerAttack: attacker?.attack,
        attackerDefense: attacker?.defense,
        defenderAttack: defender?.attack,
        defenderDefense: defender?.defense,
        attackerPosition: attacker?.position,
        defenderPosition: defender?.position,
      );
    });
  }

  void _clearBattle() {
    _commit(() {
      _battle = null;
      _inDamageStep = false;
    });
  }

  void _playLp({
    required int player,
    required LpChangeKind kind,
    required int delta,
  }) {
    _commit(() {
      _lpTick++;
      if (player == 0) {
        _selfLp = (_selfLp + delta).clamp(0, 99999);
      } else {
        _oppLp = (_oppLp + delta).clamp(0, 99999);
      }
      _lpEvent = LpChangeEvent(player: player, delta: delta, kind: kind);
    });
  }

  void _nextPhase() {
    const order = [
      DuelPhase.dp,
      DuelPhase.sp,
      DuelPhase.m1,
      DuelPhase.bp,
      DuelPhase.m2,
      DuelPhase.ep,
    ];
    _commit(
      () => _phase = order[(order.indexOf(_phase) + 1) % order.length],
    );
  }

  void _nextTurn() => _commit(() => _turnCount++);

  void _changeTimer(int delta) =>
      _commit(() => _selfTimeLeft = (_selfTimeLeft + delta).clamp(0, 9999));

  // ───────────────────────── 调试动作：决斗事件 ─────────────────────────

  /// 对象关系循环：无 → 成为对象（becomeTarget 环）→ 取对象连线 → 装备连线 → 取消 → 清空。
  void _cycleRelation() {
    const attacker = '0_4_0';
    const target = '1_4_0';
    _commit(() {
      _relationTick++;
      _linkCycle = (_linkCycle + 1) % 5;
      switch (_linkCycle) {
        case 1:
          _relationEvent = const DuelRelationEvent(
            id: 1,
            type: DuelRelationEventType.becomeTarget,
            targetKeys: [target],
          );
          _effectTargets = const {target};
          _cardLinks = <DuelCardLink>{};
        case 2:
          _relationEvent = const DuelRelationEvent(
            id: 2,
            type: DuelRelationEventType.cardTarget,
            sourceKey: attacker,
            targetKeys: [target],
          );
          _cardLinks = {
            const DuelCardLink(
              kind: DuelCardLinkKind.cardTarget,
              sourceKey: attacker,
              targetKey: target,
            ),
          };
        case 3:
          _relationEvent = const DuelRelationEvent(
            id: 3,
            type: DuelRelationEventType.equip,
            sourceKey: attacker,
            targetKeys: [target],
          );
          _cardLinks = {
            const DuelCardLink(
              kind: DuelCardLinkKind.equip,
              sourceKey: attacker,
              targetKey: target,
            ),
          };
        case 4:
          _relationEvent = const DuelRelationEvent(
            id: 4,
            type: DuelRelationEventType.cancelTarget,
            targetKeys: [target],
          );
          _effectTargets = const {};
          _cardLinks = <DuelCardLink>{};
        default:
          _relationEvent = null;
          _effectTargets = const {};
          _cardLinks = <DuelCardLink>{};
      }
      _relationEvent = _relationEvent == null
          ? null
          : DuelRelationEvent(
              id: _relationTick,
              type: _relationEvent!.type,
              sourceKey: _relationEvent!.sourceKey,
              targetKeys: _relationEvent!.targetKeys,
            );
    });
  }

  void _toggleTarget() {
    const target = '1_4_0';
    _commit(() {
      _relationTick++;
      final on = !_effectTargets.contains(target);
      _effectTargets = on ? const {target} : const {};
      _relationEvent = DuelRelationEvent(
        id: _relationTick,
        type: on ? DuelRelationEventType.becomeTarget : DuelRelationEventType.cancelTarget,
        targetKeys: const [target],
      );
    });
  }

  /// 交换（MSG_SWAP）：闪光 + 轻震。
  void _playSwap() => _commit(() => _swapTick++);

  /// 墓地→卡组（MSG_SWAP_GRAVE_DECK）：墓地飞一张卡背回主卡组。
  void _playGraveSwap() => _commit(() => _graveSwapTick++);

  /// 区域整卡更新（MSG_UPDATE_CARD）：EMZ 展示卡隐藏/显示切换。
  void _toggleEmzCard() {
    _commit(() {
      _hideEmz = !_hideEmz;
      if (_hideEmz) {
        _fieldCardsNow = Map.of(_fieldCardsNow)
          ..remove('0_4_5')
          ..remove('0_4_6');
      } else {
        _fieldCardsNow = Map.of(_fieldCardsNow)
          ..['0_4_5'] = _fieldCards['0_4_5']!
          ..['0_4_6'] = _fieldCards['0_4_6']!;
      }
    });
  }

  /// 盖放换位（MSG_SHUFFLE_SET_CARD）：魔陷区盖卡槽位闪光。
  void _toggleSetShuffle() => _commit(() => _dealShuffle = !_dealShuffle);

  /// Tag 换人（MSG_TAG_SWAP）：手牌洗切 + 卡组闪光。
  void _playTagSwap() => _commit(() {
    _tagSwapTick++;
    _handReversed = !_handReversed;
    if (_handReversed) _selfHandShuffleTick++;
  });

  /// Match Kill（MSG_MATCH_KILL）：红闪 + 强震。
  void _playMatchKill() => _commit(() => _matchKillTick++);

  /// 卡组洗切（反向映射：deckShuffleCount/tick 自增，播放层按 tick diff 洗切）。
  void _shuffleDeck(int player) => _commit(() {
    _shufflePlayer = player;
    _deckShuffle++;
  });

  void _shuffleExtra(int player) => _commit(() {
    _shufflePlayer = player;
    _extraShuffle++;
  });

  /// 卡组顶公开（MSG_DECK_TOP）：卡组槽位闪光。
  void _revealDeckTop() => _commit(() => _deckTopRevealTick++);

  /// 整副翻开（MSG_REVERSE_DECK）：双方卡组闪光。
  void _reverseDeck() => _commit(() => _reverseDeckTick++);

  // ───────────────────────── 调试动作：随机判定 ─────────────────────────

  /// 抛硬币（单枚/三枚交替）。
  bool _tossTriple = false;
  void _playTossCoin() {
    _tossTriple = !_tossTriple;
    ref.read(randomEventProvider.notifier).showCoin(
      MsgTossCoin(
        player: 0,
        results: _tossTriple ? const [0, 1, 0] : const [1],
      ),
    );
  }

  /// 掷骰子（单颗/三颗交替）。
  void _playTossDice() {
    _tossTriple = !_tossTriple;
    ref.read(randomEventProvider.notifier).showDice(
      MsgTossDice(
        player: 0,
        results: _tossTriple ? const [2, 4, 6] : const [5],
      ),
    );
  }

  /// 随机选中（2 张手牌）。
  void _playRandomSelected() {
    ref.read(randomEventProvider.notifier).showRandomSelected(
      const MsgRandomSelected(
        player: 0,
        count: 2,
        cards: [
          CardLocation(controller: 0, location: CARD_ZONE_HAND, sequence: 0),
          CardLocation(controller: 0, location: CARD_ZONE_HAND, sequence: 1),
        ],
      ),
    );
  }

  /// 清空随机判定浮层。
  void _dismissRandom() => ref.read(randomEventProvider.notifier).dismiss();

  // ───────────────────────── 调试动作：重置 ─────────────────────────

  void _reset() {
    _commit(() {
      _fieldCardsNow = Map.of(_fieldCards);
      _summonTick = 0;
      _lpTick = 0;
      _moveTick = 0;
      _swapTick = 0;
      _graveSwapTick = 0;
      _tagSwapTick = 0;
      _matchKillTick = 0;
      _attackEventId = 0;
      _relationTick = 0;
      _deckTopRevealTick = 0;
      _reverseDeckTick = 0;
      _selfHandShuffleTick = 0;
      _oppHandShuffleTick = 0;
      _drawTick = 0;
      _summonEvent = null;
      _lpEvent = null;
      _moveEvent = null;
      _drawEvent = null;
      _battle = null;
      _relationEvent = null;
      _effectTargets = const {};
      _cardLinks = <DuelCardLink>{};
      _linkCycle = 0;
      _selfLp = 8000;
      _oppLp = 8000;
      _phase = DuelPhase.m1;
      _turnCount = 3;
      _selfTimeLeft = 240;
      _oppTimeLeft = 240;
      _chainLinks.clear();
      _activatableOn = false;
      _chainSealedDemo = false;
      _solving = false;
      _deckShuffle = 0;
      _extraShuffle = 0;
      _dealShuffle = false;
      _selfGrave
        ..clear()
        ..addAll([89631139, 46986414]);
      _oppGrave
        ..clear()
        ..add(70095154);
      _selfRemoved
        ..clear()
        ..add(70781052);
      _oppRemoved.clear();
      _selfExtra
        ..clear()
        ..addAll([23995346, 84013237]);
      _oppExtra
        ..clear()
        ..add(23995346);
      _handReversed = false;
      _hideEmz = false;
      _fieldFaceDownDemo = false;
      _selectDemo = 0;
      _inDamageStep = false;
    });
    ref.read(randomEventProvider.notifier).dismiss();
    _pc.read(selectProvider.notifier).resetForNewDuel();
    _pc.read(cardConfirmProvider.notifier).dismissConfirmPanel();
    _noticeTimer?.cancel();
    _notice = null;
  }

  // ───────────────────────── 调试动作：弹窗 / 选择提示 ─────────────────────────

  ProviderContainer get _pc => _promptContainerRef;

  void _showPrompt(SelectPrompt prompt, {String? hint, bool cancelable = true}) {
    final selectN = _pc.read(selectProvider.notifier);
    if (hint != null) selectN.setSelectHint(hint);
    selectN.setSelect(prompt, cancelable: cancelable);
  }

  void _clearSelect() => _pc.read(selectProvider.notifier).resetForNewDuel();

  void _announceCardRestricted() {
    final pc = _pc;
    const isCode = 0x40000100;
    const or = 0x40000005;
    const codes = <int>[89631139, isCode, 46986414, isCode, or, 34909328, isCode, or];
    pc
        .read(selectProvider.notifier)
        .applyAnnounceCard(
          MsgAnnounceCard(player: 0, count: codes.length, codes: codes),
        );
  }

  void _announceCardFree() {
    _pc
        .read(selectProvider.notifier)
        .applyAnnounceCard(const MsgAnnounceCard(player: 0, count: 1, codes: [1]));
  }

  void _confirmReveal() {
    _pc.read(cardConfirmProvider.notifier).scheduleConfirmedReveal(
      fieldSlotKeys: const {'0_4_0'},
      handSequences: const {0},
      handOwner: 0,
      panelCodes: const {89631139},
      title: '演示：展示的卡片',
    );
  }

  void _confirmPanel() {
    _pc.read(cardConfirmProvider.notifier).showConfirmPanel(
      title: '演示：确认卡片',
      codes: const [89631139, 46986414, 34909328],
    );
  }

  void _floatPreview() {
    _pc.read(cardConfirmProvider.notifier).showFloatPreview(
      const [89631139, 46986414, 34909328],
      0,
      isExtra: false,
    );
  }

  void _dismissConfirm() =>
      _pc.read(cardConfirmProvider.notifier).dismissConfirmPanel();

  // ───────────────────────── 调试动作：猜拳 ─────────────────────────

  void _rpsChallenge() =>
      ref.read(randomEventProvider.notifier).showRpsChallenge(0);

  void _rpsReveal() => ref
      .read(randomEventProvider.notifier)
      .showRpsReveal(mine: 1, theirs: 2);

  // ───────────────────────── UI ─────────────────────────

  Widget _btn(String label, VoidCallback onTap, {bool active = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: SizedBox(
        height: 26,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: active
                ? const Color(0xFF00F0FF)
                : const Color(0xFF1E3A55),
            foregroundColor: active ? Colors.black : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 26),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 11, height: 1.1),
          ),
          onPressed: onTap,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 2, left: 2),
    child: Text(
      text,
      style: const TextStyle(color: Color(0xFF00F0FF), fontSize: 10),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final atkMod = _fieldCardsNow['0_4_0']?.attack ?? 0;
    final defMod = _fieldCardsNow['0_4_1']?.defense ?? 0;
    final level = _fieldCardsNow['0_4_0']?.level ?? 0;
    final rank = _fieldCardsNow['0_4_5']?.rank ?? 0;
    final overlay = _fieldCardsNow['0_4_5']?.overlayCount ?? 0;
    final counters =
        _fieldCardsNow['0_4_1']?.counters.values.fold<int>(0, (s, n) => s + n) ??
        0;
    final disabled = _fieldCardsNow['0_4_0']?.disabled == true;
    final link = _fieldCardsNow['0_4_6']?.link ?? 0;
    final lscale = _fieldCardsNow['0_4_4']?.lscale ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0C1220),
      appBar: AppBar(
        title: const Text('2D 场地预览（duel_room1）'),
        backgroundColor: const Color(0xFF0C1220),
        foregroundColor: Colors.white,
      ),
      body: DuelRoomViewport(
        child: Builder(
          builder: (context) {
            final spec = DuelRoomLayout.of(context);
            // 页面注入布局规格（同正式页），手牌栏与轨道按真实规格排布。
            _game.setLayoutSpec(spec);
            final scale = spec.scale;
            final anchor = fieldHudAnchorForLayout(spec);
            return Stack(
              fit: StackFit.expand,
              children: [
                ProviderScope(
                  child: RiverpodAwareGameWidget<_PreviewDuelFieldGame>(
                    key: _gameWidgetKey,
                    game: _game,
                  ),
                ),
                // 与正式对局页一致的常驻工具（设置 / 沟通 / 连锁托管三组）。
                Positioned.fill(
                  child: ProviderScope(
                    child: DuelRoomTools(
                      scale: spec.toolbarScale,
                      railRect: anchor.railRect,
                      boardRight: anchor.boardRight,
                      playing: true,
                      replay: false,
                      duelist: true,
                      onSettings: () => ScaffoldMessenger.of(context)
                          .showSnackBar(
                            const SnackBar(content: Text('场景预览不打开设置')),
                          ),
                    ),
                  ),
                ),
                // 选择提示 / 确认弹层 / 提醒 / 随机判定：对齐正式页 `duel_field_page.dart`。
                // 内层用独立的 ProviderContainer（_promptContainerRef）承载
                // selectProvider / cardConfirmProvider，调试按钮通过 _pc 直接读写。
                UncontrolledProviderScope(
                  container: _promptContainerRef,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // 选择提示层：模式判定与 respondXxx 分发全部收口在 DuelSelectPrompt。
                      DuelSelectPrompt(onInspectCard: (_) {}),
                      // 确认弹层：确认面板 / 卡组顶浮动预览 / 揭示高亮。
                      Consumer(
                        builder: (context, ref, _) {
                          final panel = ref.watch(
                            cardConfirmProvider.select((s) => s.confirmPanel),
                          );
                          final preview = ref.watch(
                            cardConfirmProvider.select(
                              (s) => (
                                isFloat: s.isFloatPreview,
                                owner: s.floatPreviewOwner,
                                isExtra: s.floatPreviewIsExtra,
                                codes: s.floatPreviewCodes,
                                index: s.floatPreviewIndex,
                              ),
                            ),
                          );
                          final confirmN =
                              ref.read(cardConfirmProvider.notifier);
                          return DuelConfirmDialog(
                            slotRectOf: (key) => _anchors?.slotRects[key],
                            panel: panel,
                            floatPreviewCodes: preview.codes,
                            floatPreviewOwner: preview.owner,
                            floatPreviewIsExtra: preview.isExtra,
                            floatPreviewIndex: preview.index,
                            isFloatPreview: preview.isFloat,
                            myController: 0,
                            cardNameBuilder: (code) => '卡 #$code',
                            onDismiss: confirmN.dismissConfirmPanel,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                // 非阻塞提醒：居中显示，有必答选择窗口时让位（同正式页）。
                Positioned.fill(
                  top: 10 * spec.uiScale,
                  child: Center(
                    child: NoticeToast(
                      scale: spec.uiScale,
                      notice: _notice,
                    ),
                  ),
                ),
                // 随机判定揭示层（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截）。
                Consumer(
                  builder: (context, ref, _) {
                    final event = ref.watch(
                      randomEventProvider.select((s) => s.event),
                    );
                    return Positioned.fill(
                      child: RandomEventOverlay(
                        event: event,
                        scale: spec.uiScale,
                        tick: ref.watch(
                          randomEventProvider.select((s) => s.tick),
                        ),
                        isSelf: event == null || event.player == 0,
                      ),
                    );
                  },
                ),
                Positioned(
                  left: 12 * scale,
                  top: 12 * scale,
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.topLeft,
                    child: Container(
                      width: 214,
                      height: 560,
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(left: 2, bottom: 2),
                            child: Text(
                              '调试',
                              style: TextStyle(
                                color: Color(0xFF00F0FF),
                                fontSize: 11,
                                letterSpacing: 2,
                              ),
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _section('卡片转场 / 决斗事件'),
                                  _btn('抽牌飞牌', _playDraw),
                                  _btn('抽牌（展示卡）', _playDrawReveal),
                                  _btn(
                                    '送墓 200ms',
                                    () => _playMove(
                                      '送墓',
                                      code: 89631139,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_MZONE,
                                      fromSequence: 0,
                                      toController: 0,
                                      toLocation: CARD_ZONE_GRAVE,
                                      toSequence: 0,
                                    ),
                                  ),
                                  _btn(
                                    '回卡组 200ms',
                                    () => _playMove(
                                      '回卡组',
                                      code: 89631139,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_MZONE,
                                      fromSequence: 2,
                                      toController: 0,
                                      toLocation: CARD_ZONE_DECK,
                                      toSequence: 0,
                                    ),
                                  ),
                                  _btn(
                                    '回额外 200ms',
                                    () => _playMove(
                                      '回额外',
                                      code: 84013237,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_MZONE,
                                      fromSequence: 5,
                                      toController: 0,
                                      toLocation: CARD_ZONE_EXTRA,
                                      toSequence: 0,
                                    ),
                                  ),
                                  _btn(
                                    '到手牌 200ms',
                                    () => _playMove(
                                      '到手牌',
                                      code: 70095154,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_SZONE,
                                      fromSequence: 1,
                                      toController: 0,
                                      toLocation: CARD_ZONE_HAND,
                                      toSequence: 1,
                                    ),
                                  ),
                                  _btn(
                                    '到除外 200ms',
                                    () => _playMove(
                                      '到除外',
                                      code: 70781052,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_SZONE,
                                      fromSequence: 0,
                                      toController: 0,
                                      toLocation: CARD_ZONE_REMOVED,
                                      toSequence: 0,
                                    ),
                                  ),
                                  _btn(
                                    '到怪兽区 200ms',
                                    () => _playMove(
                                      '到怪兽区',
                                      code: 89631139,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_MZONE,
                                      fromSequence: 0,
                                      toController: 0,
                                      toLocation: CARD_ZONE_MZONE,
                                      toSequence: 3,
                                    ),
                                  ),
                                  _btn(
                                    '到额外怪兽区 200ms',
                                    () => _playMove(
                                      '到额外怪兽区',
                                      code: 89631139,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_MZONE,
                                      fromSequence: 0,
                                      toController: 0,
                                      toLocation: CARD_ZONE_MZONE,
                                      toSequence: 4,
                                    ),
                                  ),
                                  _btn(
                                    '到魔陷区 200ms',
                                    () => _playMove(
                                      '到魔陷区',
                                      code: 70095154,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_HAND,
                                      fromSequence: 1,
                                      toController: 0,
                                      toLocation: CARD_ZONE_SZONE,
                                      toSequence: 2,
                                    ),
                                  ),
                                  _btn(
                                    '到场地区 200ms',
                                    () => _playMove(
                                      '到场地区',
                                      code: 46986414,
                                      fromController: 0,
                                      fromLocation: CARD_ZONE_HAND,
                                      fromSequence: 2,
                                      toController: 0,
                                      toLocation: CARD_ZONE_SZONE,
                                      toSequence: 5,
                                    ),
                                  ),
                                  _btn('交换（闪+震）', _playSwap),
                                  _btn('墓地→卡组', _playGraveSwap),
                                  _btn('盖放换位', _toggleSetShuffle),
                                  _btn('Tag 换人', _playTagSwap),
                                  _btn('Match Kill', _playMatchKill),
                                  _btn('卡组顶公开', _revealDeckTop),
                                  _btn('整副翻开', _reverseDeck),
                                  _btn('阶段推进（${_phase.name.toUpperCase()}）', _nextPhase),
                                  _btn('回合数 +1（T$_turnCount）', _nextTurn),
                                  _btn('倒计时 -10s（$_selfTimeLeft）', () => _changeTimer(-10)),
                                  _btn(
                                    '表示形式切换（${_fieldFaceDownDemo ? '里侧' : '表侧'}）',
                                    _togglePosChange,
                                    active: _fieldFaceDownDemo,
                                  ),
                                  _btn(
                                    '区域禁用切换（魔陷 0）',
                                    _toggleFieldDisabled,
                                  ),
                                  _btn(
                                    'EMZ 整卡切换（隐藏/显示）',
                                    _toggleEmzCard,
                                    active: _hideEmz,
                                  ),
                                  _section('可召唤 / 可发动提醒'),
                                  _btn(
                                    '可发动红点（${_activatableOn ? '开' : '关'}）',
                                    () => _commit(
                                      () => _activatableOn = !_activatableOn,
                                    ),
                                    active: _activatableOn,
                                  ),
                                  _btn(
                                    '可选卡高亮（${_selectDemo == 1 ? '开' : '关'}）',
                                    () => _commit(
                                      () => _selectDemo = _selectDemo == 1 ? 0 : 1,
                                    ),
                                    active: _selectDemo == 1,
                                  ),
                                  _btn(
                                    '放置目标（${_selectDemo == 3 ? '开' : '关'}）',
                                    () => _commit(
                                      () => _selectDemo = _selectDemo == 3 ? 0 : 3,
                                    ),
                                    active: _selectDemo == 3,
                                  ),
                                  _section('连锁'),
                                  _btn('己方入链（0_8_0）', () => _chainLink(0, 0)),
                                  _btn('对方入链（1_8_0）', () => _chainLink(1, 0)),
                                  _btn(
                                    '己方墓地入链',
                                    () => _chainLink(
                                      0,
                                      0,
                                      zone: CARD_ZONE_GRAVE,
                                    ),
                                  ),
                                  _btn(
                                    '对方墓地入链',
                                    () => _chainLink(
                                      1,
                                      0,
                                      zone: CARD_ZONE_GRAVE,
                                    ),
                                  ),
                                  _btn(
                                    '己方除外入链',
                                    () => _chainLink(
                                      0,
                                      0,
                                      zone: CARD_ZONE_REMOVED,
                                    ),
                                  ),
                                  _btn(
                                    '对方除外入链',
                                    () => _chainLink(
                                      1,
                                      0,
                                      zone: CARD_ZONE_REMOVED,
                                    ),
                                  ),
                                  _btn('结算当前连锁', _chainSolving),
                                  _btn('完成当前连锁', _chainSolved),
                                  _btn('无效最后一环', _chainNegate, active: _chainLinks.isNotEmpty && (_chainLinks.last.negated || _chainLinks.last.disabled)),
                                  _btn('封印 / 解封', _chainSeal, active: _chainSealedDemo),
                                  _btn('结束连锁（清栈）', _chainEnd),
                                  _section('卡面显示信息'),
                                  _btn('攻修正循环（攻 $atkMod）', _cycleAtkMod),
                                  _btn('守修正循环（守 $defMod）', _cycleDefMod),
                                  _btn('指示物 +1（共 $counters）', _addCounter),
                                  _btn('指示物 -1', _removeCounter),
                                  _btn('超量素材 +1（素材 $overlay）', _cycleOverlay),
                                  _btn('星级循环（★$level）', _cycleLevel),
                                  _btn('阶级循环（阶$rank）', _cycleRank),
                                  _btn('连接循环（LINK $link）', _cycleLink),
                                  _btn('灵摆刻度循环（刻 $lscale）', _cyclePendulum),
                                  _btn('攻守缺失切换', _toggleAtkKnown),
                                  _btn(
                                    '禁用态切换（${disabled ? '开' : '关'}）',
                                    _toggleDisabled,
                                    active: disabled,
                                  ),
                                  _btn('EMZ 星/阶/连切换', _cycleEmzForm),
                                  _btn('对象关系循环', _cycleRelation, active: _linkCycle > 0),
                                  _btn('取对象开关', _toggleTarget, active: _effectTargets.isNotEmpty),
                                  _section('效果'),
                                  _btn('召唤特效（通常）', () => _playSummon(SummonEffectType.normal)),
                                  _btn('特召特效', () => _playSummon(SummonEffectType.special)),
                                  _btn('超量特效', () => _playSummon(SummonEffectType.xyz)),
                                  _btn('同调特效', () => _playSummon(SummonEffectType.synchro)),
                                  _btn('融合特效', () => _playSummon(SummonEffectType.fusion)),
                                  _btn('连接特效', () => _playSummon(SummonEffectType.link)),
                                  _btn('反转特效', () => _playSummon(SummonEffectType.flip)),
                                  _btn('仪式特效', () => _playSummon(SummonEffectType.ritual)),
                                  _btn('盖放特效', () => _playSummon(SummonEffectType.set)),
                                  _btn('攻击+光束', () => _playAttack()),
                                  _btn('直接攻击', () => _playAttack(direct: true)),
                                  _btn('战斗结算更新', _playBattleResolve),
                                  _btn('清除战斗表现', _clearBattle),
                                  _btn(
                                    'LP 伤害 -800（我方 $_selfLp）',
                                    () => _playLp(
                                      player: 0,
                                      kind: LpChangeKind.damage,
                                      delta: -800,
                                    ),
                                  ),
                                  _btn(
                                    'LP 回复 +1200（对方 $_oppLp）',
                                    () => _playLp(
                                      player: 1,
                                      kind: LpChangeKind.recover,
                                      delta: 1200,
                                    ),
                                  ),
                                  _btn(
                                    'LP 支付 -500（我方 $_selfLp）',
                                    () => _playLp(
                                      player: 0,
                                      kind: LpChangeKind.pay,
                                      delta: -500,
                                    ),
                                  ),
                                  _btn(
                                    'LP 变值 -2000（对方 $_oppLp）',
                                    () => _playLp(
                                      player: 1,
                                      kind: LpChangeKind.set,
                                      delta: -2000,
                                    ),
                                  ),
                                  _section('弹窗 / 选择提示'),
                                  _btn(
                                    '是否 / 效果确认',
                                    () => _showPrompt(
                                      const EffectYnPrompt(),
                                      hint: '演示：是否发动效果？',
                                    ),
                                  ),
                                  _btn(
                                    '选项',
                                    () => _showPrompt(
                                      const OptionPrompt(
                                        options: [
                                          SelectOption(code: 0, label: '选项 A'),
                                          SelectOption(code: 0, label: '选项 B'),
                                          SelectOption(code: 0, label: '选项 C'),
                                        ],
                                      ),
                                      hint: '演示：请选择一项',
                                    ),
                                  ),
                                  _btn(
                                    '表示形式',
                                    () => _showPrompt(
                                      const PositionPrompt(
                                        options: [
                                          SelectOption(code: 89631139, position: 0x1),
                                          SelectOption(code: 89631139, position: 0x4),
                                          SelectOption(code: 89631139, position: 0x8),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '卡网格',
                                    () => _showPrompt(
                                      const CardPrompt(
                                        min: 1,
                                        max: 2,
                                        options: [
                                          SelectOption(code: 89631139),
                                          SelectOption(code: 46986414),
                                          SelectOption(code: 34909328),
                                        ],
                                      ),
                                      hint: '演示：选择 1-2 张卡',
                                    ),
                                  ),
                                  _btn(
                                    '指示物',
                                    () => _showPrompt(
                                      const CounterPrompt(
                                        counterRequired: 2,
                                        options: [
                                          SelectOption(code: 89631139, level: 2),
                                          SelectOption(code: 46986414, level: 2),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '排序',
                                    () => _showPrompt(
                                      const SortPrompt(
                                        options: [
                                          SelectOption(code: 89631139),
                                          SelectOption(code: 46986414),
                                          SelectOption(code: 34909328),
                                        ],
                                      ),
                                      hint: '演示：按顺序点击卡片排序',
                                    ),
                                  ),
                                  _btn(
                                    '是否执行（可以把卡放回）',
                                    () => _showPrompt(const YesNoPrompt()),
                                  ),
                                  _btn(
                                    '连锁（选择要发动的卡）',
                                    () => _showPrompt(
                                      const ChainPrompt(
                                        options: [
                                          SelectOption(code: 89631139),
                                          SelectOption(code: 46986414),
                                        ],
                                      ),
                                      hint: '演示：是否连锁发动？',
                                    ),
                                  ),
                                  _btn(
                                    '放置（选择区域/槽位）',
                                    () => _showPrompt(
                                      const PlacePrompt(
                                        options: [
                                          SelectOption(
                                            code: 0,
                                            zone: CARD_ZONE_SZONE,
                                            sequence: 0,
                                          ),
                                          SelectOption(
                                            code: 0,
                                            zone: CARD_ZONE_SZONE,
                                            sequence: 1,
                                          ),
                                        ],
                                      ),
                                      hint: '演示：请选择放置位置',
                                    ),
                                  ),
                                  _btn(
                                    '解放（选择解放的怪兽）',
                                    () => _showPrompt(
                                      const TributePrompt(
                                        options: [
                                          SelectOption(code: 89631139),
                                          SelectOption(code: 46986414),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '按等级合计（sum_target）',
                                    () => _showPrompt(
                                      const SumPrompt(
                                        options: [
                                          SelectOption(code: 89631139, level: 4),
                                          SelectOption(code: 46986414, level: 4),
                                        ],
                                        min: 1,
                                        max: 2,
                                        sumTarget: 8,
                                      ),
                                      hint: '演示：选择合计等级 8 的卡',
                                    ),
                                  ),
                                  _btn(
                                    '解除选择（可保证完成）',
                                    () => _showPrompt(
                                      const UnselectPrompt(
                                        options: [
                                          SelectOption(code: 89631139),
                                          SelectOption(code: 46986414),
                                        ],
                                        finishable: true,
                                        initialSelectedIndices: [0],
                                      ),
                                    ),
                                  ),
                                  _btn('宣言卡名（受限）', _announceCardRestricted),
                                  _btn('宣言卡名（自由）', _announceCardFree),
                                  _btn(
                                    '宣言数值',
                                    () => _showPrompt(
                                      const AnnounceNumberPrompt(
                                        options: [
                                          SelectOption(code: 1, label: '1'),
                                          SelectOption(code: 2, label: '2'),
                                          SelectOption(code: 3, label: '3'),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '宣言属性',
                                    () => _showPrompt(
                                      const AnnounceAttribPrompt(
                                        options: [
                                          SelectOption(code: 1, label: '光'),
                                          SelectOption(code: 2, label: '暗'),
                                          SelectOption(code: 4, label: '地'),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '宣言种族',
                                    () => _showPrompt(
                                      const AnnounceRacePrompt(
                                        options: [
                                          SelectOption(code: 1, label: '龙'),
                                          SelectOption(code: 2, label: '魔法师'),
                                        ],
                                      ),
                                    ),
                                  ),
                                  _btn(
                                    '空闲指令（阶段菜单）',
                                    () => _showPrompt(const IdleCmdPrompt()),
                                  ),
                                  _btn(
                                    '战斗指令（阶段菜单）',
                                    () => _showPrompt(const BattleCmdPrompt()),
                                  ),
                                  _btn('取消当前选择', _clearSelect),
                                  _btn('揭示（高亮→1.5s 面板）', _confirmReveal),
                                  _btn('顶卡（卡组顶公开）', _revealDeckTop),
                                  _btn('翻组（整副翻开）', _reverseDeck),
                                  _btn('确认（多卡面板）', _confirmPanel),
                                  _btn('浮卡（卡组顶部）', _floatPreview),
                                  _btn('关闭确认弹层', _dismissConfirm),
                                  _section('提醒（NoticeToast）'),
                                  _btn('提醒：信息（info）', () => _showNotice(DuelNoticeKind.info)),
                                  _btn('提醒：成功（success）', () => _showNotice(DuelNoticeKind.success)),
                                  _btn('提醒：警告（warning）', () => _showNotice(DuelNoticeKind.warning)),
                                  _btn('提醒：危险（danger）', () => _showNotice(DuelNoticeKind.danger)),
                                  _btn('提醒：循环切换', _cycleNotice),
                                  _section('随机判定'),
                                  _btn('抛硬币', _playTossCoin),
                                  _btn('掷骰子', _playTossDice),
                                  _btn('随机选中（2 张）', _playRandomSelected),
                                  _btn('猜拳出题', _rpsChallenge),
                                  _btn('猜拳结果', _rpsReveal),
                                  _btn('清空随机判定', _dismissRandom),
                                  _section('场景 / 重置'),
                                  _btn('我方主卡组洗切', () => _shuffleDeck(0)),
                                  _btn('对方主卡组洗切', () => _shuffleDeck(1)),
                                  _btn('我方额外洗切', () => _shuffleExtra(0)),
                                  _btn('手牌洗切', _handShuffle),
                                  _btn('重置', _reset),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
