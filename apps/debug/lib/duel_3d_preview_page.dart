import 'package:duel_room3/field/widgets/screen_hands.dart';
import 'package:duel_room3/field/models/duel_stage.dart';
import 'package:duel_room3/field/widgets/field_chrome.dart';
import 'package:duel_room3/field/widgets/arena_backdrop.dart';
import 'package:duel_room3/field/field_interaction.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duel_room3/field/vfx/vfx_runtime.dart';
import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/widgets/menus/hud_action.dart';
import 'package:duelink/duelink.dart'
    show
        CardLocation,
        CARD_ZONE_SZONE,
        DuelPhase,
        MsgDeckTop,
        MsgReverseDeck,
        MsgAnnounceCard,
        MsgChained,
        MsgChaining,
        MsgChainSolved,
        MsgChainSolving,
        MsgRandomSelected,
        MsgShuffleSetCard,
        MsgTossCoin,
        MsgTossDice;
import 'package:duel_room3/field/components/phase_rail/phase_rail_geometry.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:duel_room3/field/components/card/card_state.dart';
import 'package:duel_room3/field/util/hud.dart';
import 'package:duel_room3/field/widgets/top_bar/top_bar.dart';
import 'package:duel_room3/field/widgets/phase_banner.dart';
import 'package:duel_room3/field/widgets/confirm/confirm_cards_dialog.dart';
import 'package:duel_room3/field/widgets/confirm/confirm_floating_card.dart';
import 'package:biz/widgets/card_detail_inspector.dart';
import 'package:duel_room3/field/duel_select_overlay.dart';
import 'package:duel_room3/field/duel_3d_game.dart';
import 'package:duel_room3/field/models/card_menu_request.dart';
import 'package:duel_room3/field/widgets/menus/card_menu_overlay.dart';
import 'package:duel_room3/theme/hud_theme.dart';
import 'package:biz/duel/states/duel_board_state.dart';
import 'package:vector_math/vector_math.dart' show Vector3;
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:duelink/duelink.dart'
    show POS_FACEUP_ATTACK, POS_FACEUP_DEFENSE, POS_FACEDOWN_DEFENSE;
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/action_menu_state.dart';

/// 3D 场景调试预览页：不连服务器，直接摆 mock 立牌 + 触发全套效果。
///
/// 用途：1) 无服务器验收 3D 渲染；2) 效果调参。
///
/// **全屏沉浸**：不挂 AppBar、隐藏系统栏。3D 画幅就是整个屏幕，才能和
/// 设计稿 F00（1600×900）的比例对得上——挂 AppBar 时画布只剩
/// 2400×785（3.06:1），场地会被压到屏宽的 43%，看起来又小又平。
class Duel3DPreviewPage extends StatefulWidget {
  const Duel3DPreviewPage({super.key});

  @override
  State<Duel3DPreviewPage> createState() => _Duel3DPreviewPageState();
}

class _Duel3DPreviewPageState extends State<Duel3DPreviewPage> {
  final _gameWidgetKey = GlobalKey<RiverpodAwareGameWidgetState<Duel3DGame>>();
  late final Duel3DGame _game;

  // 场地/手牌用的卡号。全部取自仓库测试用例，并已用 ygopro 卡库核对过
  // 类型（通常怪兽 / 超量 / 融合 / 魔法 / 陷阱 / 场地魔法），摆位才说得通。
  static const _blueEyes = 89631139; // 青眼白龙（通常怪兽）
  static const _darkMagician = 46986414; // 黑魔导（通常怪兽）
  static const _mysticalElf = 15025844; // 神圣精灵（通常怪兽）
  static const _celticGuardian = 91152256; // 精灵剑士（通常怪兽）
  static const _xyzMonster = 34909328; // 雷火沸动死旋爆震机（超量）
  static const _fusionMonster = 84058253; // 嵌合狂暴龙（融合）
  static const _potOfGreed = 55144522; // 强欲之壶（通常魔法）
  static const _trapHole = 4206964; // 落穴（通常陷阱）
  static const _fieldSpell = 47355498; // 王家长眠之谷（场地魔法）

  bool _gpuReady = false;
  Object? _gpuError;
  bool _autoDemoOn = false;
  bool _showDebug = true;

  /// 右上角卡片转场 / 卡片效果调试面板默认展开。
  bool _showTransitionPanel = true;
  bool _showEffectsPanel = true;
  bool _showModalPanel = true;

  /// 最后一次点击的屏幕坐标（全局）：卡片菜单锚在这点（官方 showMenu）。
  Offset? _lastTap;

  /// 点击判定：按下点 + 按下时间（Listener 自己算「点」还是「拖」）。
  Offset? _tapDownAt;
  Duration _tapDownTime = Duration.zero;

  /// 最近一次点击的命中结果 / 菜单异常（显示在左下角，用来定位
  /// 「点了没反应」是拾取没命中，还是菜单没弹出来）。
  String _tapInfo = '未点击';

  /// 卡片菜单里可切换的调试状态（只影响角标渲染）。
  bool _mockChainOn = false;

  bool _showBadgePanel = true;
  static const _badgeKey = '0_4_0';
  static const _baseMonster = FieldCard(
    code: _blueEyes,
    controller: 0,
    zone: 4,
    sequence: 0,
    position: POS_FACEUP_ATTACK,
    level: 8,
    attack: 3000,
    baseAttack: 3000,
    defense: 2500,
    baseDefense: 2500,
  );

  /// 当前阶段：换值即重播 F03 阶段横幅（等价 `MSG_NEW_PHASE`）。
  DuelPhase _phase = DuelPhase.bp;

  ///
  /// 预览页不连服务器，但右上工具栏要显示 `TURN 04 / M1 / 02:14` 这种
  /// 真实排版——空着就看不出「等宽字体 + 斜杠留白」的观感对不对。

  /// 预览用的倒计时（秒），每次点「阶段 +1」重置。
  ///
  /// 真实对局里这是服务端下发的剩余时间；这里只做视觉验收，所以用一个
  /// 单调递增的假值，让 `mm:ss` 的位数变化（9:59 → 10:00）能被看到。
  int _timer = 134;

  /// 手牌张数（验收「不论多少张数都是扇形」：1~12 张逐档可切）。
  int _handCount = 5;

  Timer? _timerTick;

  @override
  void initState() {
    super.initState();
    // 沉浸式全屏 + 横屏：验收画幅必须铺满整块屏幕。
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    unawaited(_prepareScene());
  }

  Future<void> _prepareScene() async {
    try {
      // WebGPU 需要异步拿到 device，构造 Game 前必须完成初始化。
      await Duel3DGame.ensureGpuBackend();
      if (!mounted) return;
      // 洗切内容仍写 duelShuffleProvider，但预览页自行播放动效；不监听洗切状态，
      // 避免 provider 变化触发空 board 快照重放覆盖静态演示卡。
      _game = Duel3DGame(
        screenHud: true,
        myController: 0,
        listenShuffle: false,
        listenConfirm: false,
      );
      // 点导轨切阶段（预览页没有回合限制，随时可点）。
      _game.canTapPhase = true;
      // 点卡 → 弹官方菜单。预览页没有 provider，菜单项是调试开关。
      _game.onHandCardTap = (sequence, code) {
        _showInspector(code);
        _openCardMenu(
          '手牌 #${sequence + 1} · ${_cardTitle(code)}',
          handIndex: sequence,
        );
      };
      _game.onFieldCardTap = (zoneKey) {
        final card = _mockCards[zoneKey];
        if (card != null) _showInspector(card.code);
        final name = card == null ? '未知卡' : _cardTitle(card.code);
        _openCardMenu('$name · $zoneKey', zoneKey: zoneKey);
      };
      // 空地砖也要有反馈：预览页没有真实对局动作，至少弹一个场地菜单，
      // 否则点非卡牌区域看起来像「点击完全没生效」。
      _game.onSlotTap = (slotId) {
        _openCardMenu('场地卡槽 · $slotId');
      };
      _game.onPhaseTap = (phaseIndex) {
        setState(() => _phase = PhaseRailGeometry.phases[phaseIndex]);
        _syncHud();
      };
      // 倒计时每秒走一格：只有 `TURN 04 / M1 / 02:14` 会变，用来验收等宽
      // 排版下的位宽抖动（`9:59 → 10:00` 那一格最明显）。
      _timerTick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _timer <= 0) return;
        setState(() => _timer--);
      });
      setState(() => _gpuReady = true);
      await _game.loaded;
      if (!mounted) return;
      _seedMockField();
      // 场景就绪回放可能晚于本方法（就绪前缓存的空快照），再种一次保证
      // 演示卡一定在就绪之后落地（重复种是幂等的：同一份 mock 快照）。
      unawaited(
        _game.sceneReady.then((_) {
          if (!mounted) return;
          _seedMockField();
        }),
      );
      _syncAutoDemo();
    } catch (error) {
      if (mounted) setState(() => _gpuError = error);
    }
  }

  /// 自动循环演出（默认关闭：静帧才方便和设计稿逐项比对）。
  Timer? _autoDemo;
  int _demoStep = 0;

  static const _demoSteps = <String>[
    'draw',
    'summon',
    'draw',
    'attack',
    'draw',
    'damage',
  ];

  void _syncAutoDemo() {
    _autoDemo?.cancel();
    _autoDemo = null;
    if (!_autoDemoOn) return;
    _autoDemo = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (!mounted) return;
      switch (_demoSteps[_demoStep % _demoSteps.length]) {
        case 'summon':
          _playSummon();
        case 'attack':
          _playAttack();
        case 'damage':
          _playLpDemo();
        case 'draw':
          _playDraw();
      }
      _demoStep++;
    });
  }

  void _toggleAutoDemo() {
    setState(() => _autoDemoOn = !_autoDemoOn);
    _syncAutoDemo();
  }

  @override
  void dispose() {
    _autoDemo?.cancel();
    _timerTick?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  /// 按设计稿摆一帧：怪兽/魔陷/场地/侧区各就位，手牌 5 张。
  ///
  /// key 的 zone 段是 ocgcore 位掩码：1 = 卡组、4 = 怪兽区（额外怪兽区 =
  /// seq 5/6）、8 = 魔陷区（seq 5 = 场地魔法）、16 = 墓地、32 = 除外、
  /// 64 = 额外卡组。
  void _seedMockField() {
    if (!mounted) return;
    _mockCards
      ..clear()
      ..addAll({
        // ── 我方 ──────────────────────────────────────────────
        _badgeKey: _baseMonster,
        '0_4_1': _mockCard(
          '0_4_1',
          _darkMagician,
          POS_FACEUP_DEFENSE,
        ).copyWith(level: 7, attack: 2500, defense: 2100),
        // 额外怪兽区只能放额外卡组召唤出来的怪兽：超量怪 + 2 个素材。
        '0_4_5': _mockCard(
          '0_4_5',
          _xyzMonster,
          POS_FACEUP_ATTACK,
          overlay: 2,
        ), // 超量：2 个叠放素材
        '0_8_0': _mockCard('0_8_0', _potOfGreed, POS_FACEUP_ATTACK),
        '0_8_1': _mockCard('0_8_1', _trapHole, POS_FACEDOWN_DEFENSE),
        '0_8_5': _mockCard('0_8_5', _fieldSpell, POS_FACEUP_ATTACK),
        '0_1_0': _mockCard('0_1_0', _blueEyes, POS_FACEDOWN_DEFENSE),
        '0_16_0': _mockCard('0_16_0', _mysticalElf, POS_FACEUP_ATTACK),
        '0_32_0': _mockCard('0_32_0', _celticGuardian, POS_FACEUP_ATTACK),
        '0_64_0': _mockCard('0_64_0', _fusionMonster, POS_FACEUP_ATTACK),
        // ── 对方 ──────────────────────────────────────────────
        '1_4_0': _mockCard('1_4_0', _darkMagician, POS_FACEUP_ATTACK),
        '1_4_2': _mockCard('1_4_2', _blueEyes, POS_FACEDOWN_DEFENSE),
        '1_8_1': _mockCard('1_8_1', _trapHole, POS_FACEDOWN_DEFENSE),
        '1_1_0': _mockCard('1_1_0', _darkMagician, POS_FACEDOWN_DEFENSE),
        '1_16_0': _mockCard('1_16_0', _celticGuardian, POS_FACEUP_ATTACK),
        '1_32_0': _mockCard('1_32_0', _mysticalElf, POS_FACEUP_ATTACK),
        '1_64_0': _mockCard('1_64_0', _xyzMonster, POS_FACEUP_ATTACK),
      });
    _game.zoneGrid.applySnapshot(_mockCards, stackCounts: _stackCounts);
    _game.zoneGrid.setAlert(_badgeKey, false);
    for (final key in const [_badgeKey, '0_4_1', '1_4_0']) {
      _game.zoneGrid.setChainSequence(key, null);
    }
    _mockChainOn = false;
    _syncHud();
    setState(() {});
  }

  /// 牌堆张数（只用于「有没有叠放感」的观感验收）。
  static const _stackCounts = <String, int>{
    'self_deck': 31,
    'opp_deck': 28,
    'self_extra': 12,
    'opp_extra': 9,
    'self_grave': 6,
    'opp_grave': 4,
    'self_banish': 3,
    'opp_banish': 1, // 只有一张：不画堆叠
  };

  /// 把 mock 数据喂给 3D HUD（手牌扇形 / 阶段导轨 / 双方名牌）。
  ///
  /// 正式对局里这一步由 `DuelStatePlayback._syncHud()` 从 `DuelFieldState` 驱动；
  /// 预览页没有 bridge、也没有服务器，所以必须**自己调一次**——否则
  /// `HandFanComponent` 的 `codes` 永远是空列表（一张卡都不建），
  /// `Duel3DGame` 的名牌文案也停在默认值。
  void _syncHud() {
    // 手牌：两侧同张数，逐档比对「不论多少张数都是同一把扇形」。
    _game.handFanSelf.setCodes(_handCodes(_handCount));
    _game.handFanOpp.setCodes(List<int>.filled(_handCount, 0));

    _game.phaseRail.setPhase(_phase);

    _game
      ..selfLabel = 'DUELIST  ·  LP 8000'
      ..oppLabel = 'NEON_RIVAL  ·  LP 6300'
      // 倒计时在场地中央（两块 EMZ 之间），不在右上工具栏。
      ..setTimer(_timerLabel, mine: _phase.index.isEven);
  }

  /// 张数超出 demo 卡表时循环取卡，保证任意张数都有卡面。
  static const _handCards = [
    _blueEyes,
    _darkMagician,
    _mysticalElf,
    _potOfGreed,
    _trapHole,
  ];

  List<int> _handCodes(int n) =>
      List<int>.generate(n, (i) => _handCards[i % _handCards.length]);

  void _changeHandCount(int delta) {
    setState(() => _handCount = (_handCount + delta).clamp(1, 12));
    _syncHud();
  }

  /// mock 场面快照（离场演出要「少一张」，所以得自己维护一份）。
  final Map<String, FieldCard> _mockCards = {};

  /// 离场演出：把一张卡按设计稿 `03 动效时间轴` 第 02/04/05 行送走。
  void _playExit(CardExit exit) {
    final key = switch (exit) {
      CardExit.grave => '0_4_0',
      CardExit.deck => '0_4_1',
      CardExit.extra => '0_4_5',
    };
    if (!_mockCards.containsKey(key)) return;
    final next = Map.of(_mockCards)..remove(key);
    _game.zoneGrid.applySnapshot(
      next,
      exits: {key: exit},
      stackCounts: _stackCounts,
    );
    _mockCards
      ..clear()
      ..addAll(next);
  }

  /// 预览任意 A→B 飞牌。
  ///
  /// 只播 BoardVfxComponent 的临时飞牌，不推进 mock 场面：这样每个按钮都能
  /// 反复点，不会因为源卡已被上一个转场移走而失效；需要恢复按「场面复位」。
  void _playMovePreview(String sourceKey, {String? destKey, Vector3? target}) {
    if (!_mockCards.containsKey(sourceKey)) _seedMockField();
    final from = _game.zoneGrid.slotCardCenter(sourceKey);
    final to =
        target ??
        (destKey == null ? null : _game.zoneGrid.slotCardCenter(destKey));
    if (from == null || to == null) return;
    final card = _mockCards[sourceKey];
    _game.boardVfx.playCardFlight(
      from: from,
      to: to,
      code: card?.code ?? _blueEyes,
      faceDown: card == null ? false : Field3DLayout.isFacedown(card.position),
      duration: 0.32,
      trail: false,
    );
  }

  /// 所有卡片转场动作：左下调试面板和右上角快捷菜单共用这一份。
  List<_DebugAction> _cardTransitionActions() => [
    _DebugAction(label: '抽牌飞牌', shortLabel: '抽牌', onTap: _playDraw),
    _DebugAction(
      label: '送墓 240ms',
      shortLabel: '送墓',
      onTap: () => _playExit(CardExit.grave),
    ),
    _DebugAction(
      label: '回卡组 260ms',
      shortLabel: '卡组',
      onTap: () => _playExit(CardExit.deck),
    ),
    _DebugAction(
      label: '回额外 260ms',
      shortLabel: '额外',
      onTap: () => _playExit(CardExit.extra),
    ),
    _DebugAction(
      label: '到手牌 320ms',
      shortLabel: '手牌',
      onTap: () => _playMovePreview(
        '0_8_0',
        target: Field3DLayout.handFanTarget(0, _handCount, self: true),
      ),
    ),
    _DebugAction(
      label: '到除外区 320ms',
      shortLabel: '除外',
      onTap: () => _playMovePreview('0_8_1', destKey: '0_32_0'),
    ),
    _DebugAction(
      label: '到怪兽区 320ms',
      shortLabel: '怪兽',
      onTap: () => _playMovePreview('0_4_0', destKey: '0_4_2'),
    ),
    _DebugAction(
      label: '到额外怪兽区 320ms',
      shortLabel: '超量',
      onTap: () => _playMovePreview('0_4_0', destKey: '0_4_6'),
    ),
    _DebugAction(
      label: '到魔陷区 320ms',
      shortLabel: '魔陷',
      onTap: () => _playMovePreview('0_4_1', destKey: '0_8_2'),
    ),
    _DebugAction(
      label: '到场地区 320ms',
      shortLabel: '场地',
      onTap: () => _playMovePreview('0_4_5', destKey: '0_8_5'),
    ),
  ];

  /// 卡片效果动作：与转场共用右上角的紧凑面板。
  List<_DebugAction> _effectActions() => [
    _DebugAction(label: '召唤特效', shortLabel: '召唤', onTap: _playSummon),
    _DebugAction(label: '攻击+光束', shortLabel: '攻击', onTap: _playAttack),
    _DebugAction(
      label: 'LP ${_lpKindLabel(_lpDemoStep)}',
      shortLabel: 'LP',
      onTap: _playLpDemo,
    ),
  ];

  /// 可召唤 / 可发动提醒：覆盖手牌、额外卡组与全部己方区域。
  bool _remindSummon = false;
  bool _remindActivate = false;

  bool _showSummonPanel = true;

  // setAlert 接受协议槽位 key，不能传 self_grave 等场地 label。
  static const summonZoneKeys = ['0_64_0'];
  static const activateZoneKeys = ['0_16_0', '0_32_0'];

  List<_DebugAction> _summonActions() => [
    _DebugAction(
      label: _remindSummon ? '可召唤提醒 · 开' : '可召唤提醒 · 关',
      shortLabel: '可召唤',
      onTap: _toggleSummonReminder,
      highlight: _remindSummon,
    ),
    _DebugAction(
      label: _remindActivate ? '可发动提醒 · 开' : '可发动提醒 · 关',
      shortLabel: '可发动',
      onTap: _toggleActivateReminder,
      highlight: _remindActivate,
    ),
  ];

  /// 可召唤提醒：手牌扇形整扇抬起 + 额外卡组打点。
  void _toggleSummonReminder() {
    final next = !_remindSummon;
    _game.handFanSelf.setSelection(
      next ? Set<int>.of(List<int>.generate(_handCount, (i) => i)) : <int>{},
    );
    for (final key in summonZoneKeys) {
      _game.zoneGrid.setAlert(key, next);
    }
    setState(() => _remindSummon = next);
  }

  /// 可发动提醒：墓地和除外区打点。
  void _toggleActivateReminder() {
    final next = !_remindActivate;
    for (final key in activateZoneKeys) {
      _game.zoneGrid.setAlert(key, next);
    }
    setState(() => _remindActivate = next);
  }

  void _playSummon() {
    final rng = math.Random();
    final summonVfx =
        SummonEffectType.values[rng.nextInt(SummonEffectType.values.length)];
    final slot = _game.slots.firstWhere((s) => s.label == 'self_m_3');
    _game.boardVfx.playSummonVfx(slot.center, summonVfx);
    _game.cameraRig.shake(intensity: 0.1, duration: 0.3);
  }

  void _playAttack() {
    final attackerPresent = _game.zoneGrid.at('0_4_0') != null;
    final target = _game.zoneGrid.slotCardCenter('1_4_0');
    // 滑退方向要在 lunge 改位置之前定格
    final origin = _game.zoneGrid.slotCardCenter('0_4_0');
    if (!attackerPresent || target == null) return;
    _game.zoneGrid.lunge(
      '0_4_0',
      target,
      onImpact: () {
        // 被打方滑退 220ms（设计稿第 07 行「冲刺 180 + 命中 220」）
        if (origin != null) _game.zoneGrid.shove('1_4_0', target - origin);
        _game.battleVfx.playImpactVfx(target);
        _game.cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    if (origin != null) _game.battleVfx.playBeamVfx(origin, target);
  }

  /// 伤害 / 回复 / LP 飘字合并成一个演示入口：
  /// 一次点击演示「我方掉血 + 对方回血」，再点一次互换，
  /// 同时把 LP 飘字的 kind（伤害/回复/支付/变值）逐档推进。
  /// 伤害 / 回复交替开关：一次点击我方掉血、下一次互换。
  bool _demoSwapLp = false;

  /// LP 飘字逐档演示下标：伤害 / 回复 / 支付 / 变值循环。
  int _lpDemoStep = 0;

  String _lpKindLabel(int step) => switch (LpChangeKind.values[step % 4]) {
    LpChangeKind.damage => '伤害',
    LpChangeKind.recover => '回复',
    LpChangeKind.pay => '支付',
    LpChangeKind.set => '变值',
  };

  /// 抛硬币演示：单枚 + 三枚各来一次，验证多结果排版。
  void _playTossCoin() {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null) return;
    final randomN = ProviderScope.containerOf(
      ctx,
      listen: false,
    ).read(randomEventProvider.notifier);
    _tossDemoStep++;
    final results = _tossDemoStep.isEven ? <int>[1] : <int>[1, 0, 1];
    randomN.showCoin(MsgTossCoin(player: 0, results: results));
  }

  /// 掷骰子演示：单颗 + 三颗。
  void _playTossDice() {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null) return;
    final randomN = ProviderScope.containerOf(
      ctx,
      listen: false,
    ).read(randomEventProvider.notifier);
    _tossDemoStep++;
    final results = _tossDemoStep.isEven ? <int>[4] : <int>[2, 5, 1];
    randomN.showDice(MsgTossDice(player: 0, results: results));
  }

  int _tossDemoStep = 0;

  void _playLpDemo() {
    final swap = _demoSwapLp;
    _demoSwapLp = !_demoSwapLp;
    _game.selfLpComponent.show(
      LpChangeEvent(
        player: 0,
        delta: swap ? 2300 : -2300,
        kind: swap ? LpChangeKind.recover : LpChangeKind.damage,
      ),
    );
    _game.selfPlate.flash(heal: swap);
    _game.oppoLpComponent.show(
      LpChangeEvent(
        player: 1,
        delta: swap ? -1500 : 1500,
        kind: swap ? LpChangeKind.damage : LpChangeKind.recover,
      ),
    );
    _game.oppPlate.flash(heal: !swap);
    _game.cameraRig.shake(intensity: 0.12, duration: 0.3);
    final kind = LpChangeKind.values[_lpDemoStep % 4];
    final toastPlayer = _lpDemoStep % 2;
    final delta = switch (kind) {
      LpChangeKind.damage => -2400,
      LpChangeKind.recover => 1800,
      LpChangeKind.pay => -800,
      LpChangeKind.set => -1200,
    };
    final lp = toastPlayer == 0 ? _game.selfLpComponent : _game.oppoLpComponent;
    lp.show(LpChangeEvent(player: toastPlayer, delta: delta, kind: kind));
    setState(() => _lpDemoStep++);
  }

  void _playDraw() {
    // 设计稿 08 行「开场 5 张飞入」：每张 400ms、阶梯 80ms，
    // 落点是手牌扇形的第 i 个槽位（不是同一个点）。
    final selfDeck = _game.slots.firstWhere((s) => s.label == 'self_deck');
    final oppDeck = _game.slots.firstWhere((s) => s.label == 'opp_deck');
    for (var i = 0; i < 5; i++) {
      _game.boardVfx.playDrawFlight(
        selfDeck.center,
        toSelf: true,
        index: i,
        faceCode: i == 0 ? _darkMagician : null,
        duration: 0.4,
        targetOverride: Field3DLayout.handFanTarget(i, 5, self: true),
      );
    }
    // 对方抽 2 张（卡背，03 行的单张/少量抽牌节奏）
    for (var i = 0; i < 2; i++) {
      _game.boardVfx.playDrawFlight(
        oppDeck.center,
        toSelf: false,
        index: i,
        targetOverride: Field3DLayout.handFanTarget(i, 2, self: false),
      );
    }
  }

  /// 倒计时格式化成 `mm:ss`（与正式对局的 `formatDuelTimer` 同形）。
  String get _timerLabel {
    final m = _timer ~/ 60;
    final s = _timer % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  /// 右上工具栏的四个方块。
  ///
  /// 预览页不连服务器，所以这里放的是**调试动作**而不是正式对局的
  /// 赛博开关 / 日志 / 投降——但渲染路径与正式页完全一致，验收的就是
  /// 那排 34×34 方块的描边、图标尺寸与节距。
  List<HudAction> _previewActions() => [];

  @override
  Widget build(BuildContext context) {
    if (_gpuError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('3D 场景预览')),
        body: Center(
          child: Text('无法启动 3D 预览\n$_gpuError', textAlign: TextAlign.center),
        ),
      );
    }
    final hudScale = hudScaleOf(context);
    return ProviderScope(
      child: Scaffold(
        backgroundColor: HudTheme.bgDeep,
        // 不加 AppBar：3D 画布必须是整块屏幕。
        body: Stack(
          fit: StackFit.expand,
          children: [
            const ArenaBackdrop(),
            if (_gpuReady) ...[
              // 相机环视：拖拽改朝向、滚轮改距离（调试用，正式页面不挂）。
              Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    _game.orbit.zoomBy(event.scrollDelta.dy);
                  }
                },
                // 一个手势宿主同时管「拖拽环视」和「点击拾取」：分开套两层
                // GestureDetector 时内层会抢走手势竞技场，拖拽时偶尔丢事件。
                // Listener 收原始指针事件自己判定「点 / 拖」：不参与手势
                // 竞技场，所以不会被 GameWidget 内部的 opaque 命中测试挤掉。
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    _tapDownAt = event.localPosition;
                    _tapDownTime = event.timeStamp;
                  },
                  onPointerUp: (event) {
                    final down = _tapDownAt;
                    _tapDownAt = null;
                    if (down == null) return;
                    if ((event.localPosition - down).distance > 12) return;
                    if (event.timeStamp - _tapDownTime >
                        const Duration(milliseconds: 500)) {
                      return;
                    }
                    final box = context.findRenderObject();
                    if (box is! RenderBox) return;
                    _lastTap = box.localToGlobal(down);
                    _game.handleTap(down, box.size);
                    setState(() {
                      _tapInfo = _game.lastTapResult ?? '（无结果）';
                    });
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (details) =>
                        _game.orbit.orbit(details.delta.dx, details.delta.dy),
                    child: LayoutBuilder(
                      builder: (context, box) => Center(
                        child: SizedBox.fromSize(
                          size: DuelStage.resolve(box.biggest).world.size,
                          child: RiverpodAwareGameWidget<Duel3DGame>(
                            key: _gameWidgetKey,
                            game: _game,
                            overlayBuilderMap: {
                              // gameRef 已是 Duel3DGame（RiverpodAwareGameWidget 的泛型），无需再强转。
                              Duel3DGame.cardMenuOverlay: (context, gameRef) {
                                return CardMenuOverlay(
                                  request: gameRef.cardMenu,
                                  onDismiss: gameRef.closeCardMenu,
                                  onEntryTap: (entry) => entry.onTap(),
                                );
                              },
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const Positioned.fill(child: _R3PreviewChrome()),
              // 设计稿 F00 的右上角工具栏。
              //
              // 其余四块 HUD 主体（双方名牌 / 对方卡背扇形 / 阶段导轨 / 我方
              // 手牌）都由 `Duel3DGame` 内部的 3D 组件承担，不需要页面再挂；
              // 这里只剩需要 Material 点击响应的按钮组。
              //
              // 定位沿用设计稿 `588:8312`：右缘贴画布 x=1590，top 14。
              Positioned(
                right: (kHudDesignWidth - 1590) * hudScale,
                top: 14 * hudScale,
                child: TopBar(s: hudScale, actions: _previewActions()),
              ),
              // 右上角快捷转场调试：放在四个方块下方，避免遮挡设计稿 HUD。
              Positioned(
                right: (kHudDesignWidth - 1590) * hudScale,
                top: (14 + 42) * hudScale,
                bottom: 8,
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (_game.isSceneReady) ...[
                        _buildBadgePanel(),
                        const SizedBox(height: 6),
                      ],
                      _buildTransitionPanel(),
                      const SizedBox(height: 6),
                      _buildEffectPanel(),
                      const SizedBox(height: 6),
                      _buildModalPanel(),
                      const SizedBox(height: 6),
                      // 随机判定：硬币 / 骰子 / 猜拳 / 随机选中（原在「效果」里）。
                      _buildRandomPanel(),
                      const SizedBox(height: 6),
                      // 可召唤 / 可发动提醒：紧贴「弹窗」分组下方，与右侧其它
                      // 调试分组同一列，避免左下角 HUD 与右下角各自为政。
                      _buildSummonPanel(),
                      const SizedBox(height: 6),
                      // 洗切牌：独立分组，紧贴提醒面板下方。
                      _buildShufflePanel(),
                      const SizedBox(height: 6),
                      // 连锁：驱动 chain provider，CL 角标按状态渲染。
                      _buildChainPanel(),
                      const SizedBox(height: 6),
                      // 决斗事件：router 里整段对局事件的逐条演示。
                      _buildDuelEventPanel(),
                    ],
                  ),
                ),
              ),
              // 卡片详情面板调试。
              Consumer(
                builder: (context, ref, _) {
                  final overlay = ref.watch(inspectorProvider);
                  final code = overlay.inspectedCardCode;
                  if (!overlay.showInspector || code == null) {
                    return const SizedBox.shrink();
                  }
                  return Positioned(
                    left: 12,
                    top: 96,
                    bottom: 132,
                    child: CardDetailInspector(
                      code: code,
                      info: overlay.inspectedCardInfo,
                      onClose: ref
                          .read(inspectorProvider.notifier)
                          .dismissInspector,
                      width: 208,
                      maxCardWidth: 168,
                      style: HudTheme.cardDetailInspectorStyle,
                    ),
                  );
                },
              ),
              const DuelSelectOverlay(),
              // 确认多卡弹窗调试。
              Consumer(
                builder: (context, ref, _) {
                  final panel = ref.watch(
                    cardConfirmProvider.select((s) => s.confirmPanel),
                  );
                  if (panel == null) return const SizedBox.shrink();
                  return Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.65),
                      child: ConfirmCardsDialog(
                        title: panel.title,
                        codes: panel.codes,
                        cardNameBuilder: (code) => _cardTitle(code),
                        onDismiss: ref
                            .read(cardConfirmProvider.notifier)
                            .dismissConfirmPanel,
                      ),
                    ),
                  );
                },
              ),
              // 卡组顶部浮动确认卡调试。
              Consumer(
                builder: (context, ref, _) {
                  final preview = ref.watch(
                    cardConfirmProvider.select(
                      (s) => (
                        isFloat: s.isFloatPreview,
                        index: s.floatPreviewIndex,
                        codes: s.floatPreviewCodes,
                        isExtra: s.floatPreviewIsExtra,
                      ),
                    ),
                  );
                  if (!preview.isFloat) return const SizedBox.shrink();
                  return Positioned(
                    right: 150,
                    bottom: 180,
                    child: ConfirmFloatingCard(
                      codes: preview.codes,
                      currentIndex: preview.index,
                      title: preview.isExtra ? '额外卡组顶部' : '卡组顶部',
                      cardNameBuilder: (code) => _cardTitle(code),
                      onDismiss: ref
                          .read(cardConfirmProvider.notifier)
                          .dismissConfirmPanel,
                    ),
                  );
                },
              ),
              PhaseBanner(phase: _phase),
            ] else
              const Center(
                child: CircularProgressIndicator(color: HudTheme.cyan),
              ),
            // 相机调试（环视 + 回位）：贴在左上角相机 XYZ 罗盘下面。
            // 调试 HUD 展开时让位——两者都在左侧，展开会互相压住。
            if (_gpuReady && !_showDebug)
              Positioned(
                left: 24,
                top: 196 * hudScale,
                bottom: 58,
                child: SingleChildScrollView(
                  primary: false,
                  child: _buildCameraPanel(),
                ),
              ),
            // 随机判定揭示（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截点击）。
            Consumer(
              builder: (context, ref, _) {
                // 揭示层是纯组件：事件/序号/归属在这里订阅后注入。
                final event = ref.watch(
                  randomEventProvider.select((s) => s.event),
                );
                return RandomEventOverlay(
                  event: event,
                  tick: ref.watch(randomEventProvider.select((s) => s.tick)),
                  isSelf:
                      event != null &&
                      event.player ==
                          ref.watch(
                            duelBoardProvider.select((b) => b.myController),
                          ),
                );
              },
            ),
            if (_gpuReady)
              // 调试 HUD：固定左下角。
              //
              // 结构是 [面板(可滚动), 开关按钮] 的 Column 且底边贴住：
              // - 按钮永远在左下角同一个位置，不会随展开/收起跳动；
              // - 面板在按钮上方，高度不够时内部滚动 → 观感是「从下往上长」。
              Positioned(
                left: 22,
                bottom: 12,
                top: 110,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_showDebug)
                      Flexible(
                        child: SingleChildScrollView(child: _buildDebugPanel()),
                      ),
                    _buildTapReadout(),
                    _buildDebugToggle(),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showInspector(int code) {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null || code <= 0) return;
    ProviderScope.containerOf(
      ctx,
      listen: false,
    ).read(inspectorProvider.notifier).applyInspect(code, null);
  }

  /// 左下角一行点击读数：命中结果 / 菜单异常。
  Widget _buildTapReadout() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '点击: $_tapInfo',
        style: TextStyle(
          color: HudTheme.cyan.withValues(alpha: 0.85),
          fontSize: 10,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildDebugToggle() {
    return _PreviewButton(
      label: _showDebug ? '收起调试' : '调试·HUD',
      highlight: _showDebug,
      onTap: () => setState(() => _showDebug = !_showDebug),
    );
  }

  /// 左上角的相机调试面板：紧贴相机 XYZ 罗盘下方。
  void _resetCamera() => _game.resetCamera();

  static String _cardTitle(int code) {
    const names = {
      89631139: '青眼白龙',
      46986414: '黑魔导',
      15025844: '神圣精灵',
      91152256: '精灵剑士',
      34909328: '雷火沸动死旋爆震机',
      84058253: '嵌合狂暴龙',
      55144522: '强欲之壶',
      4206964: '落穴',
      47355498: '王家长眠之谷',
    };
    return names[code] ?? '#$code';
  }

  /// 卡片菜单：用 flame overlay（Duel3DGame.cardMenuOverlay）承载。
  ///
  /// overlay 是普通 Flutter widget，浮在画布之上、不参与手势竞技场，
  /// 所以不像 showMenu 那样在 GameWidget 上抢不到事件。
  void _openCardMenu(String title, {String? zoneKey, int? handIndex}) {
    final point = _lastTap;
    if (point == null) return;
    final entries = <ActionMenuEntry>[];
    entries.add(
      ActionMenuEntry(
        label: '连锁 CL ${_mockChainOn ? '清除' : '1–3'}',
        onTap: _toggleMockChain,
      ),
    );
    entries.add(
      ActionMenuEntry(
        label: '可召唤提醒 ${_remindSummon ? '关' : '开'}',
        onTap: _toggleSummonReminder,
      ),
    );
    final card = zoneKey == null ? null : _mockCards[zoneKey];
    if (card != null) {
      entries.add(
        ActionMenuEntry(
          label: _isFacedownMock(card) ? '改为表侧' : '改为里侧',
          onTap: () => _flipMockCard(zoneKey!),
        ),
      );
    }
    _game.openCardMenu(
      CardMenuRequest(
        title: title,
        entries: entries,
        anchor: point,
        handIndex: handIndex,
      ),
    );
  }

  void _toggleMockChain() {
    setState(() => _mockChainOn = !_mockChainOn);
    for (final (i, key) in const [_badgeKey, '0_4_1', '1_4_0'].indexed) {
      _game.zoneGrid.setChainSequence(key, _mockChainOn ? i + 1 : null);
    }
  }

  static bool _isFacedownMock(FieldCard card) =>
      card.position & POS_FACEDOWN_DEFENSE != 0;

  void _flipMockCard(String zoneKey) {
    final card = _mockCards[zoneKey];
    if (card == null) return;
    _updateMockCard(
      card.copyWith(
        position: _isFacedownMock(card)
            ? POS_FACEUP_ATTACK
            : POS_FACEDOWN_DEFENSE,
      ),
    );
  }

  void _updateMockCard(FieldCard card) {
    _mockCards[card.zoneKey] = card;
    _game.zoneGrid.applySnapshot(_mockCards, stackCounts: _stackCounts);
    setState(() {});
  }

  // 固定使用我方 M1。各项模拟协议字段，可叠加验证角标之间是否遮挡。
  Widget _buildBadgePanel() {
    final card = _mockCards[_badgeKey] ?? _baseMonster;
    final view = _game.zoneGrid.at(_badgeKey);
    final chain = view?.chainSequence ?? 0;
    final alert = view?.alert ?? false;
    final scales = (card.lscale ?? 0) > 0;
    final counters = card.counters.values.fold<int>(0, (sum, n) => sum + n);
    void reset({bool all = false}) {
      _updateMockCard(
        all
            ? _baseMonster.copyWith(
                level: null,
                rank: 4,
                attack: 3500,
                defense: 2000,
                lscale: 3,
                rscale: 8,
                counters: const {1: 2, 2: 1},
                overlayCount: 2,
              )
            : _baseMonster,
      );
      _game.zoneGrid
        ..setAlert(_badgeKey, all)
        ..setChainSequence(_badgeKey, all ? 2 : null);
    }

    _DebugAction item(
      String name,
      String tip,
      VoidCallback tap, [
      bool active = false,
    ]) => _DebugAction(
      label: tip,
      shortLabel: name,
      onTap: tap,
      highlight: active,
    );
    return _buildCompactPanel(
      title: '卡片信息 · 我方 M1',
      icon: Icons.style_outlined,
      expanded: _showBadgePanel,
      onToggle: () => setState(() => _showBadgePanel = !_showBadgePanel),
      buttonWidth: 58,
      actions: [
        item('全部展示', '组合示例：同时展示所有角标', () => reset(all: true)),
        item('翻面', '在表侧攻击与里侧守备间切换', () => _flipMockCard(_badgeKey)),
        item('复位', '恢复 M1 星级和基础攻守，清除角标', () => reset()),
        item(
          '攻击',
          '表侧攻击表示',
          () => _updateMockCard(card.copyWith(position: POS_FACEUP_ATTACK)),
          card.position == POS_FACEUP_ATTACK,
        ),
        item(
          '守备',
          '表侧守备，角标保持正向',
          () => _updateMockCard(card.copyWith(position: POS_FACEUP_DEFENSE)),
          card.position == POS_FACEUP_DEFENSE,
        ),
        item(
          '里侧',
          '里侧守备，隐藏星级、攻守和刻度',
          () => _updateMockCard(card.copyWith(position: POS_FACEDOWN_DEFENSE)),
          _isFacedownMock(card),
        ),
        item(
          '★8',
          '右上角 · 星级',
          () => _updateMockCard(card.copyWith(level: 8, rank: 0, link: 0)),
          card.level == 8,
        ),
        item(
          '阶4',
          '右上角 · 超量阶级',
          () => _updateMockCard(card.copyWith(level: null, rank: 4, link: 0)),
          card.rank == 4,
        ),
        item(
          'LINK3',
          '右上角 · 连接值',
          () => _updateMockCard(card.copyWith(level: null, rank: 0, link: 3)),
          card.link == 3,
        ),
        item(
          '攻↑ 守↓',
          '底部 · 3500↑/2000↓',
          () => _updateMockCard(card.copyWith(attack: 3500, defense: 2000)),
          card.attack == 3500,
        ),
        item(
          '攻↓ 守↑',
          '底部 · 2500↓/3000↑',
          () => _updateMockCard(card.copyWith(attack: 2500, defense: 3000)),
          card.attack == 2500,
        ),
        item(
          '原攻守',
          '底部 · 3000/2500',
          () => _updateMockCard(card.copyWith(attack: 3000, defense: 2500)),
          card.attack == 3000,
        ),
        item(
          '刻度 3/8',
          '灵摆左右刻度 · 显示或隐藏',
          () => _updateMockCard(
            card.copyWith(lscale: scales ? 0 : 3, rscale: scales ? 0 : 8),
          ),
          scales,
        ),
        item('红点', '单卡警示红点 · 独立模拟', () {
          _game.zoneGrid.setAlert(_badgeKey, !alert);
          setState(() {});
        }, alert),
        item('CL $chain', '左上角 · 连锁序号 1 至 3，继续点击清除', () {
          _game.zoneGrid.setChainSequence(
            _badgeKey,
            chain >= 3 ? null : chain + 1,
          );
          setState(() {});
        }, chain > 0),
        item(
          '素材 ${card.overlayCount}',
          '右下角 · 素材数 0 至 3 循环',
          _debugUpdateCard,
          card.overlayCount > 0,
        ),
        item(
          '指示 $counters +',
          '左下角 · 增加指示物',
          () => _debugCounter(add: true),
          counters > 0,
        ),
        item('指示 −', '左下角 · 移除指示物', () => _debugCounter(add: false)),
      ],
    );
  }

  Widget _buildCameraPanel() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            '相机',
            style: TextStyle(
              color: HudTheme.cyan.withValues(alpha: 0.85),
              fontSize: 11,
              letterSpacing: 2,
            ),
          ),
        ),
        _PreviewButton(label: '视角 ←', onTap: () => _game.orbit.yawBy(-0.2)),
        _PreviewButton(label: '视角 →', onTap: () => _game.orbit.yawBy(0.2)),
        _PreviewButton(label: '视角 ↑', onTap: () => _game.orbit.pitchBy(0.12)),
        _PreviewButton(label: '视角 ↓', onTap: () => _game.orbit.pitchBy(-0.12)),
        _PreviewButton(label: '默认机位', onTap: _resetCamera),
      ],
    );
  }

  /// 右上角卡片转场调试面板：默认展开，按钮可折叠。
  ///
  /// 与左下角调试面板共用 [_cardTransitionActions]；放在右上角是为了
  /// 手机横屏时不用先展开左下角长面板。
  Widget _buildTransitionPanel() => _buildCompactPanel(
    title: '卡片转场',
    icon: Icons.animation,
    expanded: _showTransitionPanel,
    onToggle: () =>
        setState(() => _showTransitionPanel = !_showTransitionPanel),
    actions: _cardTransitionActions(),
  );

  /// 右下角「可召唤 / 可发动提醒」：可召唤（手牌 + 额外卡组）
  /// 与可发动（墓地 / 除外）两个独立开关，
  /// 结构与右上角转场面板一致（标题条折叠展开）。
  Widget _buildSummonPanel() => _buildCompactPanel(
    title: '可召唤 / 可发动提醒',
    icon: Icons.notifications_active_outlined,
    expanded: _showSummonPanel,
    onToggle: () => setState(() => _showSummonPanel = !_showSummonPanel),
    actions: _summonActions(),
  );

  /// 连锁：独立分组，驱动 [duelChainProvider]（CL 角标由播放层按状态渲染）。
  bool _showChainPanel = true;

  Widget _buildChainPanel() => _buildCompactPanel(
    title: '连锁',
    icon: Icons.link,
    expanded: _showChainPanel,
    onToggle: () => setState(() => _showChainPanel = !_showChainPanel),
    actions: _chainActions(),
  );

  DuelChainNotifier? _chainN() {
    final container = _debugContainer();
    if (container == null) return null;
    return container.read(duelChainProvider.notifier);
  }

  DuelChainState? _chainState() {
    final container = _debugContainer();
    if (container == null) return null;
    return container.read(duelChainProvider);
  }

  /// 连锁动作：入链 / 结算 / 完成 / 无效 / 封印 / 结束 / 清空。
  ///
  /// 卡位选在 mock 场地确实有卡的槽位（`0_8_0` 魔法、`1_8_1` 盖牌），
  /// 这样 CL 角标能真的画出来。
  List<_DebugAction> _chainActions() => [
    _DebugAction(
      label: '己方入链（0_8_0 魔法）',
      shortLabel: '己链',
      onTap: () => _debugChainLink(controller: 0, sequence: 0),
    ),
    _DebugAction(
      label: '对方入链（1_8_1 盖牌）',
      shortLabel: '敌链',
      onTap: () => _debugChainLink(controller: 1, sequence: 1),
    ),
    _DebugAction(
      label: '结算当前连锁（MSG_CHAIN_SOLVING）',
      shortLabel: '结算',
      onTap: _debugChainSolving,
    ),
    _DebugAction(
      label: '完成当前连锁（MSG_CHAIN_SOLVED）',
      shortLabel: '完成',
      onTap: _debugChainSolved,
    ),
    _DebugAction(
      label: '无效最后一条连锁（MSG_CHAIN_NEGATED）',
      shortLabel: '无效',
      onTap: _debugChainNegate,
    ),
    _DebugAction(
      label: '封印 / 解封（MSG_CHAIN_SOLVING 后）',
      shortLabel: '封印',
      onTap: _debugChainSeal,
    ),
    _DebugAction(
      label: '结束连锁（MSG_CHAIN_END 清栈）',
      shortLabel: '结束',
      onTap: _debugChainEnd,
    ),
    _DebugAction(
      label: '清空连锁栈（新对局）',
      shortLabel: '清空',
      onTap: () => _chainN()?.clearForNewDuel(),
    ),
  ];

  void _debugChainLink({required int controller, required int sequence}) {
    final notifier = _chainN();
    if (notifier == null) return;
    final name = notifier.applyChaining(
      MsgChaining(
        code: 89631139,
        location: CardLocation(
          controller: controller,
          location: CARD_ZONE_SZONE,
          sequence: sequence,
        ),
      ),
    );
    final index = _chainState()?.chains.length ?? 1;
    notifier.handleChained(MsgChained(chainIndex: index - 1));
    _debugLog('$name 连锁发动。');
  }

  void _debugChainSolving() {
    final chain = _chainState();
    final notifier = _chainN();
    if (chain == null || notifier == null || chain.chains.isEmpty) return;
    notifier.handleChainSolving(
      MsgChainSolving(chainIndex: chain.chains.length - 1),
    );
  }

  void _debugChainSolved() {
    final chain = _chainState();
    final notifier = _chainN();
    if (chain == null || notifier == null || chain.chains.isEmpty) return;
    notifier.handleChainSolved(
      MsgChainSolved(solvedIndex: chain.chains.length - 1),
    );
  }

  void _debugChainNegate() {
    final chain = _chainState();
    final notifier = _chainN();
    if (chain == null || notifier == null || chain.chains.isEmpty) return;
    notifier.negateChain(chain.chains.length - 1);
    _debugLog('连锁被无效。');
  }

  void _debugChainSeal() {
    final chain = _chainState();
    final notifier = _chainN();
    if (chain == null || notifier == null) return;
    notifier.setChainSealed(!chain.chainSealed);
  }

  void _debugChainEnd() {
    final notifier = _chainN();
    if (notifier == null) return;
    notifier.handleChainEnd(null);
  }

  /// 决斗事件：router 里「决斗事件 start~end」整段消息各给一个按钮。
  ///
  /// 只做**视觉/战报**演示：debug 场地是 zoneGrid 静态喂的演示卡，board 里
  /// 没有牌，走真实 board 写入会被空快照重放清空（播放层已对「前后都空」
  /// 的情况做了跳过，这里仍以直接播视觉为主）。
  bool _showDuelEventPanel = true;

  /// 演示用的表侧/里侧开关（POS_CHANGE / SET 交替翻面）。

  /// 演示用的区域禁用红点开关（FIELD_DISABLED）。
  bool _fieldDisabledDemo = false;

  Widget _buildDuelEventPanel() => _buildCompactPanel(
    title: '决斗事件',
    icon: Icons.bolt,
    expanded: _showDuelEventPanel,
    onToggle: () => setState(() => _showDuelEventPanel = !_showDuelEventPanel),
    actions: _duelEventActions(),
  );

  List<_DebugAction> _duelEventActions() => [
    _DebugAction(label: 'MSG_START 对局开始', shortLabel: '开局', onTap: _debugStart),
    _DebugAction(
      label: 'MSG_NEW_TURN 新回合',
      shortLabel: '回合',
      onTap: _debugNewTurn,
    ),
    _DebugAction(
      label: 'MSG_NEW_PHASE 下一阶段',
      shortLabel: '阶段',
      onTap: _debugNewPhase,
    ),
    _DebugAction(
      label: 'MSG_LP_UPDATE 生命值同步',
      shortLabel: 'LP同',
      onTap: () => _debugLp(LpChangeKind.set, -300),
    ),
    _DebugAction(
      label: 'MSG_PAY_LP_COST 支付生命值',
      shortLabel: '付费',
      onTap: () => _debugLp(LpChangeKind.pay, -800),
    ),
    _DebugAction(
      label: 'MSG_BECOME_TARGET 成为效果对象',
      shortLabel: '取对',
      onTap: () => _debugTarget(true),
    ),
    _DebugAction(
      label: 'MSG_ATTACK 攻击宣言',
      shortLabel: '攻击',
      onTap: _playAttack,
    ),
    _DebugAction(
      label: 'MSG_ATTACK_DISABLE 攻击被无效',
      shortLabel: '攻无',
      onTap: () => _debugLog('攻击被无效。'),
    ),
    _DebugAction(
      label: 'MSG_SUMMONING 正在召唤',
      shortLabel: '召中',
      onTap: () => _debugLog('正在召唤。'),
    ),
    _DebugAction(
      label: 'MSG_SUMMONED 召唤完成（特效）',
      shortLabel: '召唤',
      onTap: _playSummon,
    ),
    _DebugAction(
      label: 'MSG_SP_SUMMONING 正在特殊召唤',
      shortLabel: '特中',
      onTap: () => _debugLog('正在特殊召唤。'),
    ),
    _DebugAction(
      label: 'MSG_SP_SUMMONED 特殊召唤完成',
      shortLabel: '特召',
      onTap: _playSummon,
    ),
    _DebugAction(
      label: 'MSG_FLIP_SUMMONING 反转召唤中',
      shortLabel: '反中',
      onTap: () => _debugLog('正在反转召唤。'),
    ),
    _DebugAction(
      label: 'MSG_FLIP_SUMMONED 反转召唤完成',
      shortLabel: '反转',
      onTap: _debugFlipSummon,
    ),
    _DebugAction(
      label: 'MSG_POS_CHANGE 表示形式变更',
      shortLabel: '表示',
      onTap: _debugPosChange,
    ),
    _DebugAction(label: 'MSG_SET 盖放卡片', shortLabel: '盖放', onTap: _debugSet),
    _DebugAction(
      label: 'MSG_ADD_COUNTER 放置指示物',
      shortLabel: '加指',
      onTap: () => _debugCounter(add: true),
    ),
    _DebugAction(
      label: 'MSG_REMOVE_COUNTER 移除指示物',
      shortLabel: '减指',
      onTap: () => _debugCounter(add: false),
    ),
    _DebugAction(
      label: 'MSG_BATTLE 战斗结算',
      shortLabel: '战斗',
      onTap: _debugBattle,
    ),
    _DebugAction(label: 'MSG_WIN 决出胜负', shortLabel: '胜负', onTap: _debugWin),
    _DebugAction(
      label: 'MSG_EQUIP 装备关系',
      shortLabel: '装备',
      onTap: () => _debugLog('装备关系已建立。'),
    ),
    _DebugAction(
      label: 'MSG_CARD_TARGET 取对象',
      shortLabel: '对象',
      onTap: () => _debugTarget(true),
    ),
    _DebugAction(
      label: 'MSG_CANCEL_TARGET 取消取对象',
      shortLabel: '消对',
      onTap: () => _debugTarget(false),
    ),
    _DebugAction(
      label: 'MSG_FIELD_DISABLED 区域禁用',
      shortLabel: '禁用',
      onTap: _debugFieldDisabled,
    ),
    _DebugAction(
      label: 'MSG_UPDATE_DATA 区域整体重建',
      shortLabel: '区更',
      onTap: _seedMockField,
    ),
    _DebugAction(
      label: 'MSG_UPDATE_CARD 单卡更新（素材 +1）',
      shortLabel: '单卡',
      onTap: _debugUpdateCard,
    ),
    _DebugAction(
      label: 'MSG_RELOAD_FIELD 整场快照',
      shortLabel: '快照',
      onTap: _seedMockField,
    ),
    _DebugAction(
      label: 'MSG_SWAP 场上交换（闪光+轻震）',
      shortLabel: '交换',
      onTap: _debugFieldSwap,
    ),
    _DebugAction(
      label: 'MSG_SWAP_GRAVE_DECK 墓地→卡组飞牌',
      shortLabel: '墓换',
      onTap: _debugGraveDeckSwap,
    ),
    _DebugAction(
      label: 'MSG_SIBYL_NAME 神托昵称（换双方名牌）',
      shortLabel: '神托',
      onTap: _debugSibylName,
    ),
    _DebugAction(
      label: 'MSG_TAG_SWAP Tag 换人（手牌+卡组顶）',
      shortLabel: '换人',
      onTap: _debugTagSwap,
    ),
    _DebugAction(
      label: 'MSG_MATCH_KILL Match Kill（红闪+强震）',
      shortLabel: 'M杀',
      onTap: _debugMatchKill,
    ),
    _DebugAction(
      label: 'MSG_AI_NAME AI 名称（换对手名牌）',
      shortLabel: 'AI名',
      onTap: _debugAiName,
    ),
  ];

  /// 新回合/开局这类「没有单独视觉」的消息：重置当前阶段 + 写战报。
  void _debugStart() {
    _seedMockField();
    setState(() => _phase = DuelPhase.dp);
    _debugLog('决斗开始。');
  }

  void _debugNewTurn() {
    setState(() => _phase = DuelPhase.dp);
    _syncHud();
    _debugLog('新回合。');
  }

  /// 阶段循环：dp → sp → m1 → bp → m2 → ep。
  void _debugNewPhase() {
    const order = [
      DuelPhase.dp,
      DuelPhase.sp,
      DuelPhase.m1,
      DuelPhase.bp,
      DuelPhase.m2,
      DuelPhase.ep,
    ];
    final next = order[(order.indexOf(_phase) + 1) % order.length];
    setState(() => _phase = next);
    _syncHud();
  }

  /// LP 变动四类（伤害/回复/支付/直接改值）：数字牌 + 名牌闪烁 + 震屏。
  void _debugLp(LpChangeKind kind, int delta) {
    _game.selfLpComponent.show(
      LpChangeEvent(player: 0, delta: delta, kind: kind),
    );
    _game.selfPlate.flash(heal: kind == LpChangeKind.recover);
    _game.cameraRig.shake(intensity: 0.12, duration: 0.3);
    _debugLog('LP 变动：$delta。');
  }

  /// 取对象 / 取消取对象：卡面红点开关（BECOME_TARGET / CANCEL_TARGET）。
  void _debugTarget(bool on) {
    _game.zoneGrid.setAlert('0_4_0', on);
    _debugLog(on ? '成为效果对象。' : '取消取对象。');
  }

  /// 反转召唤完成：把一张里侧卡翻到表侧。
  void _debugFlipSummon() {
    final card = _mockCards[_badgeKey];
    if (card == null) return;
    _updateMockCard(card.copyWith(position: POS_FACEUP_ATTACK));
    _debugLog('反转召唤成功。');
  }

  /// 战斗结算：命中爆点 + 震屏。
  void _debugBattle() {
    _game.battleVfx.playImpactVfx(
      _game.zoneGrid.slotCardCenter('0_4_0') ?? Vector3(0, 0.2, 0),
    );
    _game.cameraRig.shake(intensity: 0.2, duration: 0.35);
    _debugLog('战斗结算。');
  }

  /// 决出胜负：全场红光（结算页由房间层承担，这里只做场地提示）。
  void _debugWin() {
    _game.battleVfx.playImpactVfx(
      Vector3(0, 0.25, 0),
      color: const ui.Color(0xFFFFD166),
    );
    _game.cameraRig.shake(intensity: 0.3, duration: 0.5);
    _debugLog('决出胜负。');
  }

  void _debugLog(String text) {
    _debugContainer()?.read(duelLogProvider.notifier).addLog(text);
  }

  /// MSG_SWAP：中心闪光 + 镜头轻震（与播放层 `_playFieldSwap` 同观感）。
  void _debugFieldSwap() {
    VfxRuntime.instance.particles.burst(
      origin: Vector3(0, 0.22, 0),
      color: const ui.Color(0xFFB7E7FF),
      count: 20,
      speed: 2.4,
      life: 0.5,
    );
    _game.cameraRig.shake(intensity: 0.10, duration: 0.22);
    _debugLog('场上卡片交换位置。');
  }

  /// MSG_SWAP_GRAVE_DECK：一张卡背从墓地飞回卡组。
  void _debugGraveDeckSwap() {
    final grave = _game.slots.firstWhere((s) => s.label == 'self_grave');
    final deck = _game.slots.firstWhere((s) => s.label == 'self_deck');
    _game.boardVfx.playCardFlight(
      from: grave.center + Vector3(0, 0.06, 0),
      to: deck.center + Vector3(0, 0.06, 0),
      faceDown: true,
      duration: 0.34,
    );
    _debugLog('墓地与卡组交换。');
  }

  /// MSG_TAG_SWAP：手牌重排 + 卡组顶翻开 + 卡组槽位粒子。
  void _debugTagSwap() {
    _game.handFanSelf.playShuffle();
    _game.zoneGrid.pileOf('self_deck')?.playDeckTopFlip();
    final deck = _game.slots.firstWhere((s) => s.label == 'self_deck');
    _game.zoneGrid.pileOf('self_deck')?.playDeckTopPulse();
    VfxRuntime.instance.particles.burst(
      origin: deck.center + Vector3(0, 0.18, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 12,
      speed: 1.5,
      life: 0.5,
    );
    _debugLog('Tag 换人。');
  }

  /// MSG_MATCH_KILL：全场红闪 + 强震。
  void _debugMatchKill() {
    _game.battleVfx.playImpactVfx(
      Vector3(0, 0.25, 0),
      color: const ui.Color(0xFFFF6B6B),
    );
    _game.cameraRig.shake(intensity: 0.35, duration: 0.5);
    _debugLog('Match Kill。');
  }

  /// MSG_AI_NAME：换对手名牌文案。
  void _debugAiName() {
    _game.oppLabel = 'AI·演示';
    _debugLog('AI：AI·演示。');
  }

  /// MSG_SIBYL_NAME：换双方名牌文案。
  void _debugSibylName() {
    _game.selfLabel = '神托·我';
    _game.oppLabel = '神托·敌';
    _debugLog('昵称：神托·我 / 神托·敌。');
  }

  /// MSG_UPDATE_CARD：改一张卡的素材数（卡面右下角计数）。
  void _debugUpdateCard() {
    final card = _mockCards[_badgeKey];
    if (card == null) return;
    final next = (card.overlayCount + 1) % 4;
    _updateMockCard(card.copyWith(overlayCount: next));
    _debugLog('单卡数据更新：素材 $next。');
  }

  /// MSG_FIELD_DISABLED：区域禁用用右上角红点示意（场地没有单独的禁用贴图）。
  void _debugFieldDisabled() {
    _fieldDisabledDemo = !_fieldDisabledDemo;
    _game.zoneGrid.setAlert('0_8_0', _fieldDisabledDemo);
    _debugLog('区域禁用状态已更新。');
  }

  /// MSG_POS_CHANGE：翻转一张卡的表示形式（表侧/里侧）。
  void _debugPosChange() {
    _flipMockCard(_badgeKey);
    _debugLog('表示形式变更。');
  }

  /// MSG_SET：把魔陷区一张卡翻到背面（盖放）。
  void _debugSet() {
    final card = _game.zoneGrid.at('0_8_0');
    final code = _mockCards['0_8_0']?.code ?? 46986414;
    card?.setFace(code: code, faceDown: true);
    _debugLog('卡片已盖放。');
  }

  /// MSG_ADD_COUNTER / MSG_REMOVE_COUNTER：指示物 +1 / -1。
  void _debugCounter({required bool add}) {
    final card = _mockCards[_badgeKey];
    if (card == null || (!add && card.counters.isEmpty)) return;
    _updateMockCard(
      card.withCounter(add ? 1 : card.counters.keys.first, add ? 1 : -1),
    );
    _debugLog(add ? '放置指示物。' : '移除指示物。');
  }

  /// 随机判定：独立一个调试分组（硬币 / 骰子 / 猜拳 / 随机选中）。
  bool _showRandomPanel = true;

  Widget _buildRandomPanel() => _buildCompactPanel(
    title: '随机判定',
    icon: Icons.casino_outlined,
    expanded: _showRandomPanel,
    onToggle: () => setState(() => _showRandomPanel = !_showRandomPanel),
    actions: _randomActions(),
  );

  /// 随机判定动作：全部走 [RandomEventNotifier]，与真实消息同一入口。
  List<_DebugAction> _randomActions() {
    RandomEventNotifier? notifier() {
      final container = _debugContainer();
      if (container == null) return null;
      return container.read(randomEventProvider.notifier);
    }

    return [
      _DebugAction(
        label: '抛硬币（单枚/三枚交替）',
        shortLabel: '硬币',
        onTap: _playTossCoin,
      ),
      _DebugAction(
        label: '掷骰子（单颗/三颗交替）',
        shortLabel: '骰子',
        onTap: _playTossDice,
      ),
      _DebugAction(
        label: '猜拳出题（本机作答）',
        shortLabel: '猜拳',
        onTap: () => notifier()?.showRpsChallenge(0),
      ),
      _DebugAction(
        label: '猜拳结果（1 剪刀 / 2 石头）',
        shortLabel: '拳果',
        onTap: () => notifier()?.showRpsReveal(mine: 1, theirs: 2),
      ),
      _DebugAction(
        label: '随机选中（2 张）',
        shortLabel: '选中',
        onTap: () => notifier()?.showRandomSelected(
          const MsgRandomSelected(
            player: 0,
            count: 2,
            cards: [
              CardLocation(controller: 0, location: 0x02, sequence: 0),
              CardLocation(controller: 0, location: 0x02, sequence: 1),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '清空随机判定浮层',
        shortLabel: '清空',
        onTap: () => notifier()?.dismiss(),
      ),
    ];
  }

  /// 洗切牌：独立一个调试分组（挂在「可召唤 / 可发动提醒」下方）。
  bool _showShufflePanel = true;

  Widget _buildShufflePanel() => _buildCompactPanel(
    title: '洗切牌',
    icon: Icons.shuffle,
    expanded: _showShufflePanel,
    onToggle: () => setState(() => _showShufflePanel = !_showShufflePanel),
    actions: _shuffleActions(),
  );

  /// 洗切调试动作：走真实 provider 管线（内容 → shuffle，动效 tick → effect），
  /// 与 router 的分工一致，用来验证「点一次 = 一次洗切」的完整链路。
  List<_DebugAction> _shuffleActions() => [
    _DebugAction(
      label: '我方主卡组洗切',
      shortLabel: '主·己',
      onTap: () => _debugShuffleDeck(self: true),
    ),
    _DebugAction(
      label: '对方主卡组洗切',
      shortLabel: '主·敌',
      onTap: () => _debugShuffleDeck(self: false),
    ),
    _DebugAction(
      label: '我方额外卡组洗切',
      shortLabel: '额外',
      onTap: () => _debugShuffleExtra(self: true),
    ),
    _DebugAction(
      label: '我方手牌洗切',
      shortLabel: '手牌',
      onTap: () => _debugShuffleHand(self: true),
    ),
    _DebugAction(
      label: '盖放卡换位（MSG_SHUFFLE_SET_CARD）',
      shortLabel: '盖卡',
      onTap: _debugShuffleSetCard,
    ),
  ];

  /// 调试按钮取容器：与抛硬币等演示一致，用游戏 key 的 context。
  ProviderContainer? _debugContainer() {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null) return null;
    return ProviderScope.containerOf(ctx, listen: false);
  }

  /// 洗切内容：只写 shuffle provider（计数/触发方）。
  ///
  /// **不写 effect 的洗切 tick**：debug 页的场地是 `zoneGrid` 直接喂的静态
  /// 演示卡（board 里没有牌），而 `Duel3DGame` 监听 effect 变化会用「空
  /// board 快照」重放一次 diff —— 一推 tick 就会把演示卡全清空。真实房间
  /// 里 board 有牌，那条路径才是正确的；这里只验证「内容 + 动效」的观感。
  ///
  /// 动效由本页直接调对应 VFX 组件播放（与旧的直接演示一致）。
  void _debugShuffleDeck({required bool self}) {
    final container = _debugContainer();
    if (container == null) return;
    final myController = container.read(duelBoardProvider).myController;
    final player = self ? myController : 1 - myController;
    container
        .read(duelShuffleProvider.notifier)
        .applyDeckShuffle(player, myController: myController);
    _playDeckShuffleVfx(self ? 'self_deck' : 'opp_deck');
  }

  void _debugShuffleExtra({required bool self}) {
    final container = _debugContainer();
    if (container == null) return;
    final myController = container.read(duelBoardProvider).myController;
    final player = self ? myController : 1 - myController;
    container
        .read(duelShuffleProvider.notifier)
        .applyExtraShuffle(player, myController: myController);
    _playDeckShuffleVfx(self ? 'self_extra' : 'opp_extra');
  }

  void _debugShuffleHand({required bool self}) {
    final container = _debugContainer();
    if (container == null) return;
    final myController = container.read(duelBoardProvider).myController;
    final player = self ? myController : 1 - myController;
    container.read(duelShuffleProvider.notifier).applyHandShuffle(player);
    // 手牌洗切：两侧扇形抖动 + 粒子（与 MSG_SHUFFLE_HAND 的观感一致）。
    _game.handFanSelf.playShuffle();
    _game.handFanOpp.playShuffle();
    for (final isSelf in [true, false]) {
      final base = Field3DLayout.handFanBase(self: isSelf);
      VfxRuntime.instance.particles.burst(
        origin: base + Vector3(0, 0.12, 0),
        color: const ui.Color(0xFF9FE8FF),
        count: 10,
        speed: 1.0,
        life: 0.45,
      );
    }
  }

  /// 盖放卡换位：内容写洗切层（哪些卡位被换），动效本页直接播。
  ///
  /// 与其它洗切按钮同理：不推 effect 的换位 tick（debug 场地不是 board
  /// 驱动的，推了会被空快照重放清空演示卡）。
  void _debugShuffleSetCard() {
    final container = _debugContainer();
    if (container == null) return;
    final board = container.read(duelBoardProvider);
    final myController = board.myController;
    final from = <CardLocation>[
      CardLocation(
        controller: myController,
        location: CARD_ZONE_SZONE,
        sequence: 0,
      ),
      CardLocation(
        controller: myController,
        location: CARD_ZONE_SZONE,
        sequence: 1,
      ),
    ];
    container
        .read(duelShuffleProvider.notifier)
        .applySetCardShuffle(
          MsgShuffleSetCard(
            zone: CARD_ZONE_SZONE,
            count: from.length,
            fromLocations: from,
            overlayLocations: const [],
          ),
        );
    for (final loc in from) {
      _playSetCardShuffleVfx(
        board.fieldCardKey(loc.controller, loc.location, loc.sequence),
      );
    }
  }

  /// 单张盖卡的换位动效：卡槽脉冲 + 淡紫粒子。
  void _playSetCardShuffleVfx(String zoneKey) {
    _game.zoneGrid.playSetCardShuffle(zoneKey);
  }

  /// 卡组洗切动效（09 行「切洗」）：卡堆抖动 280ms + 粒子爆发。
  void _playDeckShuffleVfx(String deckLabel) {
    _game.zoneGrid.pileOf(deckLabel)?.playShuffle();
  }

  Widget _buildEffectPanel() => _buildCompactPanel(
    title: '效果',
    icon: Icons.auto_awesome,
    expanded: _showEffectsPanel,
    onToggle: () => setState(() => _showEffectsPanel = !_showEffectsPanel),
    actions: _effectActions(),
  );

  Widget _buildModalPanel() => _buildCompactPanel(
    title: '弹窗',
    icon: Icons.layers,
    expanded: _showModalPanel,
    onToggle: () => setState(() => _showModalPanel = !_showModalPanel),
    actions: _modalActions(),
  );

  List<_DebugAction> _modalActions() {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null) return const [];
    final container = ProviderScope.containerOf(ctx, listen: false);
    final selectN = container.read(selectProvider.notifier);
    final confirmN = container.read(cardConfirmProvider.notifier);
    // 预览页固定按 0 号玩家（先攻方）演示。
    //
    // 提示文案与可取消性是作答槽位元数据（SelectState.hint / cancelable），
    // 不再挂在题面上：提示走 setSelectHint 的待消费缓存，与真实链路一致。
    void show(SelectPrompt prompt, {String? hint, bool cancelable = true}) {
      if (hint != null) selectN.setSelectHint(hint);
      selectN.setSelect(prompt, cancelable: cancelable);
    }

    return [
      _DebugAction(
        label: '是否 / 效果确认',
        shortLabel: '是否',
        onTap: () => show(const EffectYnPrompt(), hint: '演示：是否发动效果？'),
      ),
      _DebugAction(
        label: '选项',
        shortLabel: '选项',
        onTap: () => show(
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
      _DebugAction(
        label: '表示形式',
        shortLabel: '表示',
        onTap: () => show(
          const PositionPrompt(
            options: [
              SelectOption(code: 89631139, position: 0x1),
              SelectOption(code: 89631139, position: 0x4),
              SelectOption(code: 89631139, position: 0x8),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '卡网格',
        shortLabel: '卡网',
        onTap: () => show(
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
      _DebugAction(
        label: '指示物',
        shortLabel: '指示',
        onTap: () => show(
          const CounterPrompt(
            counterRequired: 2,
            options: [
              SelectOption(code: 89631139, level: 2),
              SelectOption(code: 46986414, level: 2),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '排序',
        shortLabel: '排序',
        onTap: () => show(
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
      _DebugAction(
        label: '是否执行（可以把卡放回）',
        shortLabel: '执行',
        onTap: () => show(const YesNoPrompt()),
      ),
      _DebugAction(
        label: '连锁（选择要发动的卡）',
        shortLabel: '连锁',
        onTap: () => show(
          const ChainPrompt(
            options: [
              SelectOption(code: 89631139),
              SelectOption(code: 46986414),
            ],
          ),
          hint: '演示：是否连锁发动？',
        ),
      ),
      _DebugAction(
        label: '放置（选择区域/槽位）',
        shortLabel: '放置',
        onTap: () => show(
          const PlacePrompt(
            options: [
              SelectOption(code: 0, zone: CARD_ZONE_SZONE, sequence: 0),
              SelectOption(code: 0, zone: CARD_ZONE_SZONE, sequence: 1),
            ],
          ),
          hint: '演示：请选择放置位置',
        ),
      ),
      _DebugAction(
        label: '解放（选择解放的怪兽）',
        shortLabel: '解放',
        onTap: () => show(
          const TributePrompt(
            options: [
              SelectOption(code: 89631139),
              SelectOption(code: 46986414),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '按等级合计（sum_target）',
        shortLabel: '合计',
        onTap: () => show(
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
      _DebugAction(
        label: '解除选择（可保证完成）',
        shortLabel: '取消',
        onTap: () => show(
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
      _DebugAction(
        label: '宣言卡名（受限：只能宣言列表里的卡）',
        shortLabel: '宣卡',
        onTap: _debugAnnounceCard,
      ),
      _DebugAction(
        label: '宣言卡名（自由：任意卡名，列表为空）',
        shortLabel: '自由',
        onTap: () => _debugAnnounceCardFree(selectN),
      ),
      _DebugAction(
        label: '宣言数值',
        shortLabel: '宣数',
        onTap: () => show(
          const AnnounceNumberPrompt(
            options: [
              SelectOption(code: 1, label: '1'),
              SelectOption(code: 2, label: '2'),
              SelectOption(code: 3, label: '3'),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '宣言属性',
        shortLabel: '宣属',
        onTap: () => show(
          const AnnounceAttribPrompt(
            options: [
              SelectOption(code: 1, label: '光'),
              SelectOption(code: 2, label: '暗'),
              SelectOption(code: 4, label: '地'),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '宣言种族',
        shortLabel: '宣族',
        onTap: () => show(
          const AnnounceRacePrompt(
            options: [
              SelectOption(code: 1, label: '龙'),
              SelectOption(code: 2, label: '魔法师'),
            ],
          ),
        ),
      ),
      _DebugAction(
        label: '空闲指令（阶段菜单）',
        shortLabel: '指令',
        onTap: () => show(const IdleCmdPrompt()),
      ),
      _DebugAction(
        label: '战斗指令（阶段菜单）',
        shortLabel: '战斗',
        onTap: () => show(const BattleCmdPrompt()),
      ),
      _DebugAction(
        label: '场上/手牌高亮 → 1.5s 后弹确认面板',
        shortLabel: '揭示',
        onTap: () => confirmN.scheduleConfirmedReveal(
          fieldSlotKeys: const {'0_4_0'},
          handSequences: const {0},
          handOwner: 0,
          panelCodes: const {89631139},
          title: '演示：展示的卡片',
        ),
      ),
      _DebugAction(
        label: '卡组顶公开（翻面 tween）',
        shortLabel: '顶卡',
        onTap: () => _debugDeckTopReveal(confirmN),
      ),
      _DebugAction(
        label: '卡组翻转（整副翻开）',
        shortLabel: '翻组',
        onTap: () => _debugReverseDeck(confirmN),
      ),
      _DebugAction(
        label: '多卡确认弹窗',
        shortLabel: '确认',
        onTap: () => confirmN.showConfirmPanel(
          title: '演示：确认卡片',
          codes: const [89631139, 46986414, 34909328],
        ),
      ),
      _DebugAction(
        label: '卡组顶部浮卡',
        shortLabel: '浮卡',
        onTap: () => confirmN.showFloatPreview(
          const [89631139, 46986414, 34909328],
          0,
          isExtra: false,
        ),
      ),
    ];
  }

  /// 受限宣言（抹杀之指名者这类）：RPN 条件 = 三个卡码各自 ISCODE 再 OR。
  ///
  /// 弹窗的可宣言列表来自 `SelectState.announceCardDeclarableCodes`，由
  /// [SelectNotifier.applyAnnounceCard] 从消息的 RPN 表达式解析；直接构造
  /// `AnnounceCardPrompt()` 不带集合会退化成「自由宣言」（搜索框 + 空列表），
  /// 看起来就像「没有可宣言的卡」。
  void _debugAnnounceCard() {
    final container = _debugContainer();
    if (container == null) return;
    const isCode = 0x40000100;
    const or = 0x40000005;
    const codes = <int>[
      89631139,
      isCode,
      46986414,
      isCode,
      or,
      34909328,
      isCode,
      or,
    ];
    container
        .read(selectProvider.notifier)
        .applyAnnounceCard(
          MsgAnnounceCard(player: 0, count: codes.length, codes: codes),
        );
  }

  /// 自由宣言（`Duel.AnnounceCard` 的 select_options = [1]）：列表为空是
  /// 预期行为，靠搜索框输入卡名。
  void _debugAnnounceCardFree(SelectNotifier selectN) {
    selectN.applyAnnounceCard(
      const MsgAnnounceCard(player: 0, count: 1, codes: [1]),
    );
  }

  /// 卡组顶公开（MSG_DECK_TOP）：写确认层 + 播翻面 tween。
  ///
  /// 顶卡由 `PileComponent.setDeckTop` 在确认层状态变化时创建；创建后
  /// 再调 `PileComponent.playDeckTopFlip` 播「卡背 → 卡面」。
  void _debugDeckTopReveal(CardConfirmNotifier confirmN) {
    confirmN.handleDeckTop(
      const MsgDeckTop(
        player: 0,
        sequence: 0,
        code: 89631139,
        isReversed: true,
      ),
    );
    _game.zoneGrid.pileOf('self_deck')?.playDeckTopFlip();
  }

  /// 卡组翻转（MSG_REVERSE_DECK）：写确认层内容 + 两侧卡组脉冲。
  void _debugReverseDeck(CardConfirmNotifier confirmN) {
    confirmN.handleReverseDeck(
      const MsgReverseDeck(player: 0, count: 2, cards: [89631139, 46986414]),
    );
    for (final label in const ['self_deck', 'opp_deck']) {
      final slot = _game.slots.firstWhere(
        (s) => s.label == label,
        orElse: () => _game.slots.first,
      );
      _game.zoneGrid.pileOf(slot.label)?.playDeckTopPulse();
    }
  }

  /// 右上角紧凑调试面板：转场 / 卡片效果共用同一套布局。
  Widget _buildCompactPanel({
    required String title,
    required IconData icon,
    required bool expanded,
    required VoidCallback onToggle,
    required List<_DebugAction> actions,
    double buttonWidth = 34,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF183D62),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF22E6FF).withValues(alpha: 0.22),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: HudTheme.cyan),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: const TextStyle(
                    color: HudTheme.cyan,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  size: 15,
                  color: HudTheme.cyan,
                ),
              ],
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 6),
          Container(
            width: 194,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF0A1421).withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF22E6FF).withValues(alpha: 0.22),
              ),
            ),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final action in actions)
                  SizedBox(
                    width: buttonWidth,
                    child: Tooltip(
                      message: action.label,
                      child: _MiniTransitionButton(
                        label: action.shortLabel,
                        onTap: action.onTap,
                        highlight: action.highlight,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// 调试面板：按「转场动画 / 卡片效果 / 场面机位」分组，别混成一个长列表。
  Widget _buildDebugPanel() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GroupTitle('场面'),
        _PreviewButton(label: '场面复位', onTap: _seedMockField),
        _PreviewButton(
          label: '手牌 $_handCount 张 · ＋1',
          onTap: () => _changeHandCount(1),
        ),
        _PreviewButton(label: '手牌 −1', onTap: () => _changeHandCount(-1)),
        _PreviewButton(
          label: _autoDemoOn ? '演示中 · 停' : '自动演示 · 开',
          highlight: _autoDemoOn,
          onTap: _toggleAutoDemo,
        ),
      ],
    );
  }
}

class _DebugAction {
  const _DebugAction({
    required this.label,
    required this.shortLabel,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final String shortLabel;
  final VoidCallback onTap;
  final bool highlight;
}

class _MiniTransitionButton extends StatelessWidget {
  const _MiniTransitionButton({
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: highlight ? HudTheme.cyan : HudTheme.cyanDim,
          foregroundColor: highlight ? HudTheme.bgDeep : Colors.white,
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          textStyle: const TextStyle(fontSize: 11, height: 1.1),
        ),
        onPressed: onTap,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _PreviewButton extends StatelessWidget {
  const _PreviewButton({
    required this.label,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: SizedBox(
        height: 26,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: highlight ? HudTheme.cyan : HudTheme.cyanDim,
            foregroundColor: highlight ? HudTheme.bgDeep : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 26),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(fontSize: 12, height: 1.1),
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      ),
    );
  }
}

/// 用卡槽 key（controller_zone_sequence）造一张 mock 场上卡。
FieldCard _mockCard(String key, int code, int position, {int overlay = 0}) {
  final parts = key.split('_').map(int.parse).toList();
  return FieldCard(
    code: code,
    controller: parts[0],
    zone: parts[1],
    sequence: parts[2],
    position: position,
    overlayCount: overlay,
  );
}

/// 调试面板的分组小标题。
class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4, left: 2),
      child: Text(
        text,
        style: TextStyle(
          color: HudTheme.cyan.withValues(alpha: 0.85),
          fontSize: 11,
          letterSpacing: 2,
        ),
      ),
    );
  }
}

class _R3PreviewChrome extends ConsumerStatefulWidget {
  const _R3PreviewChrome();
  @override
  ConsumerState<_R3PreviewChrome> createState() => _R3PreviewChromeState();
}

class _R3PreviewChromeState extends ConsumerState<_R3PreviewChrome> {
  late final FieldInteraction input = FieldInteraction(ref);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, box) {
        final stage = DuelStage.resolve(box.biggest);
        Widget tools(bool communication) => FieldTools(
          input: input,
          panel: FieldPanel.closed,
          compact: false,
          duelist: true,
          camera: null,
          effects: true,
          communication: communication,
          onTool: (tool) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('预览工具 · ${tool.name}')));
          },
        );
        return Stack(
          children: [
            for (final self in [false, true])
              StageLayer(
                rect: stage.life(self),
                scale: stage.life(self).width / 192,
                child: IgnorePointer(
                  child: FieldScore(self: self, players: const []),
                ),
              ),
            Positioned.fill(child: ScreenHands(input: input)),
            WorldStageLayer(
              world: stage.world,
              position: const Offset(3.32, -.55),
              worldSize: const Size(.56, 2.60),
              designSize: const Size(75, 268),
              child: FieldRail(input: input),
            ),
            WorldStageLayer(
              world: stage.world,
              position: const Offset(-3.82, .55),
              worldSize: const Size(.54, 1.8),
              designSize: const Size(44, 176),
              child: const FieldResponse(),
            ),
            StageLayer(
              rect: stage.tools,
              scale: stage.toolsScale,
              child: tools(false),
            ),
            WorldStageLayer(
              world: stage.world,
              position: const Offset(3.97, .7),
              worldSize: const Size(.50, 1.04),
              designSize: const Size(44, 88),
              child: tools(true),
            ),
          ],
        );
      },
    ),
  );
}
