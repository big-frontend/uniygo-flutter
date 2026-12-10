import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/widgets/menus/hud_action.dart';
import 'package:duelink/duelink.dart' show DuelPhase, MsgTossCoin, MsgTossDice;
import 'package:duel_room3/field/components/phase_rail/phase_rail_geometry.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/widgets/random_event_overlay.dart';
import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:duel_room3/field/components/card/card_state.dart';
import 'package:duel_room3/field/util/hud.dart';
import 'package:duel_room3/field/widgets/top_bar/top_bar.dart';
import 'package:duel_room3/field/widgets/phase_banner.dart';
import 'package:duel_room3/field/widgets/confirm/confirm_cards_dialog.dart';
import 'package:duel_room3/field/widgets/confirm/confirm_floating_card.dart';
import 'package:duel_room3/field/widgets/inspector/card_detail_inspector.dart';
import 'package:duel_room3/field/duel_select_overlay.dart';
import 'package:duel_room3/field/duel_3d_game.dart';
import 'package:duel_room3/field/models/card_menu_request.dart';
import 'package:duel_room3/field/widgets/menus/card_menu_overlay.dart';
import 'package:duel_room3/theme/hud_theme.dart';
import 'package:biz/duel/states/duel_effect_state.dart';
import 'package:flame_3d/core.dart';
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
  final _gameWidgetKey =
      GlobalKey<RiverpodAwareGameWidgetState<Duel3DGame>>();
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

  /// 可发动提醒（右上角红点）的两个开关：怪兽 / 魔陷。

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
    _game = Duel3DGame(myController: 0);
    // 点导轨切阶段（预览页没有回合限制，随时可点）。
    _game.canTapPhase = true;
    // 点卡 → 弹官方菜单。预览页没有 provider，菜单项是调试开关。
    _game.onHandCardTap = (sequence, code) {
      _showInspector(code);
      _openCardMenu(
        '手牌 #' + (sequence + 1).toString() + ' · ' + _cardTitle(code),
        handIndex: sequence,
      );
    };
    _game.onFieldCardTap = (zoneKey) {
      final card = _mockCards[zoneKey];
      if (card != null) _showInspector(card.code);
      final name = card == null ? '未知卡' : _cardTitle(card.code);
      _openCardMenu(name + ' · ' + zoneKey, zoneKey: zoneKey);
    };
    // 空地砖也要有反馈：预览页没有真实对局动作，至少弹一个场地菜单，
    // 否则点非卡牌区域看起来像「点击完全没生效」。
    _game.onSlotTap = (slotId) {
      _openCardMenu('场地卡槽 · ' + slotId);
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
    // 先等 GpuBackend（shader 预载）就绪再挂载 GameWidget，
    // 再等场景装配完成（game.loaded）后摆牌。
    Duel3DGame.ensureGpuBackend().then((_) async {
      if (!mounted) return;
      setState(() => _gpuReady = true);
      await _game.loaded;
      _seedMockField();
      _syncAutoDemo();
    });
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
        '0_4_0': _mockCard('0_4_0', _blueEyes, POS_FACEUP_ATTACK),
        '0_4_1': _mockCard('0_4_1', _darkMagician, POS_FACEUP_DEFENSE),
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
    _syncHud();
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
    _game.zoneGrid.applySnapshot(next, exits: {key: exit});
    _mockCards
      ..clear()
      ..addAll(next);
  }

  /// 预览任意 A→B 飞牌。
  ///
  /// 只播 EffectsManager 的临时飞牌，不推进 mock 场面：这样每个按钮都能
  /// 反复点，不会因为源卡已被上一个转场移走而失效；需要恢复按「场面复位」。
  void _playMovePreview(
    String sourceKey, {
    String? destKey,
    Vector3? target,
  }) {
    if (!_mockCards.containsKey(sourceKey)) _seedMockField();
    final from = _game.zoneGrid.slotCardCenter(sourceKey);
    final to = target ??
        (destKey == null ? null : _game.zoneGrid.slotCardCenter(destKey));
    if (from == null || to == null) return;
    final card = _mockCards[sourceKey];
    _game.effects.playCardFlight(
      from: from,
      to: to,
      code: card?.code ?? _blueEyes,
      faceDown: card == null
          ? false
          : Field3DLayout.isFacedown(card.position),
      duration: 0.32,
      trail: false,
    );
  }

  /// 所有卡片转场动作：左下调试面板和右上角快捷菜单共用这一份。
  List<_DebugAction>
  _cardTransitionActions() => [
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
    _DebugAction(
      label: '卡组洗牌 280ms',
      shortLabel: '牌堆',
      onTap: _playDeckShuffle,
    ),
    _DebugAction(
      label: '手牌洗牌',
      shortLabel: '手牌',
      onTap: _playHandShuffle,
    ),
    _DebugAction(label: '召唤特效', shortLabel: '召唤', onTap: _playSummon),
    _DebugAction(label: '攻击+光束', shortLabel: '攻击', onTap: _playAttack),
    _DebugAction(
      label: 'LP ${_lpKindLabel(_lpDemoStep)}',
      shortLabel: 'LP',
      onTap: _playLpDemo,
    ),
    _DebugAction(label: '连锁 CL', shortLabel: '连锁', onTap: _playChain),
    _DebugAction(label: '抛硬币', shortLabel: '硬币', onTap: _playTossCoin),
    _DebugAction(label: '掷骰子', shortLabel: '骰子', onTap: _playTossDice),
  ];

  /// 可召唤 / 可发动提醒：覆盖手牌、额外卡组与全部己方区域。
  bool _remindSummon = false;
  bool _remindActivate = false;

  bool _showSummonPanel = true;

  /// 可召唤提醒：额外怪兽区（手牌另由手牌扇形高亮承担）。
  static const summonZoneKeys = <String>['emz_1', 'emz_2'];

  /// 可发动提醒：场地魔法 / 魔陷区 5 格 / 墓地 / 除外 / 额外怪兽区。
  static const activateZoneKeys = <String>[
    'self_field',
    'self_st_0',
    'self_st_1',
    'self_st_2',
    'self_st_3',
    'self_st_4',
    'self_grave',
    'self_banish',
    'emz_1',
    'emz_2',
  ];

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

  /// 可召唤提醒：手牌扇形整扇抬起 + 额外怪兽区打点。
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

  /// 可发动提醒：场地 / 魔陷 / 墓地 / 除外 / 额外怪兽区全部打点。
  void _toggleActivateReminder() {
    final next = !_remindActivate;
    for (final key in activateZoneKeys) {
      _game.zoneGrid.setAlert(key, next);
    }
    setState(() => _remindActivate = next);
  }

  void _playSummon() {
    final rng = math.Random();
    final fx = SummonEffectType.values[rng.nextInt(SummonEffectType.values.length)];
    final slot = _game.slots.firstWhere((s) => s.label == 'self_m_3');
    _game.effects.playSummonFx(slot.center, fx);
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
        _game.effects.playImpactFx(target);
        _game.cameraRig.shake(intensity: 0.22, duration: 0.4);
      },
    );
    if (origin != null) _game.effects.playBeamFx(origin, target);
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
    final randomN = ProviderScope.containerOf(ctx, listen: false)
        .read(randomEventProvider.notifier);
    _tossDemoStep++;
    final results = _tossDemoStep.isEven ? <int>[1] : <int>[1, 0, 1];
    randomN.showCoin(MsgTossCoin(player: 0, results: results));
  }

  /// 掷骰子演示：单颗 + 三颗。
  void _playTossDice() {
    final ctx = _gameWidgetKey.currentContext;
    if (ctx == null) return;
    final randomN = ProviderScope.containerOf(ctx, listen: false)
        .read(randomEventProvider.notifier);
    _tossDemoStep++;
    final results = _tossDemoStep.isEven ? <int>[4] : <int>[2, 5, 1];
    randomN.showDice(MsgTossDice(player: 0, results: results));
  }

  int _tossDemoStep = 0;

  void _playLpDemo() {
    final swap = _demoSwapLp;
    _demoSwapLp = !_demoSwapLp;
    _game.effects.showLpChange(
      LpChangeEvent(
        player: 0,
        delta: swap ? 2300 : -2300,
        kind: swap ? LpChangeKind.recover : LpChangeKind.damage,
      ),
    );
    _game.selfPlate.flash(heal: swap);
    _game.effects.showLpChange(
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
    _game.effects.showLpChange(
      LpChangeEvent(player: toastPlayer, delta: delta, kind: kind),
    );
    setState(() => _lpDemoStep++);
  }

  /// 连锁标记：点一次三张卡显示 CL1/CL2/CL3，再点一次清空。
  bool _chainDemoOn = false;

  void _playChain() {
    _chainDemoOn = !_chainDemoOn;
    const keys = ['0_4_0', '0_4_1', '1_4_0'];
    for (var i = 0; i < keys.length; i++) {
      // 卡面左上角同步 CL 角标（真实对局由桥接层按连锁链写入）。
      _game.zoneGrid.setChainSequence(
        keys[i],
        _chainDemoOn ? i + 1 : null,
      );
    }
  }

  void _playDeckShuffle() {
    // 09 行「切洗」：卡堆抖动 280ms + 粒子爆发。
    final deck = _game.slots.firstWhere((s) => s.label == 'self_deck');
    _game.effects.playDeckShuffle(deck.center);
    _game.effects.particles.burst(
      origin: deck.center + Vector3(0, 0.2, 0),
      color: const ui.Color(0xFF9FE8FF),
      count: 14,
      speed: 1.6,
      life: 0.6,
    );
  }

  void _playHandShuffle() {
    // 手牌洗切：让扇形里的卡沿弧线重新排位，两侧各自洗。
    _game.handFanSelf.playShuffle();
    _game.handFanOpp.playShuffle();
    for (final self in [true, false]) {
      final base = Field3DLayout.handFanBase(self: self);
      _game.effects.particles.burst(
        origin: base + Vector3(0, 0.12, 0),
        color: const ui.Color(0xFF9FE8FF),
        count: 10,
        speed: 1.0,
        life: 0.45,
      );
    }
  }

  void _playDraw() {
    // 设计稿 08 行「开场 5 张飞入」：每张 400ms、阶梯 80ms，
    // 落点是手牌扇形的第 i 个槽位（不是同一个点）。
    final selfDeck = _game.slots.firstWhere((s) => s.label == 'self_deck');
    final oppDeck = _game.slots.firstWhere((s) => s.label == 'opp_deck');
    for (var i = 0; i < 5; i++) {
      _game.effects.playDrawFlight(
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
      _game.effects.playDrawFlight(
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
  List<HudAction> _previewActions() => [

  ];

  @override
  Widget build(BuildContext context) {
    final hudScale = hudScaleOf(context);
    return ProviderScope(
      child: Scaffold(
        backgroundColor: HudTheme.bgDeep,
      // 不加 AppBar：3D 画布必须是整块屏幕。
      body: Stack(
        fit: StackFit.expand,
        children: [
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
                  onPanUpdate: (details) => _game.orbit.orbit(
                    details.delta.dx,
                    details.delta.dy,
                  ),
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
              child: TopBar(
                s: hudScale,
                actions: _previewActions(),
              ),
            ),
            // 右上角快捷转场调试：放在四个方块下方，避免遮挡设计稿 HUD。
            Positioned(
              right: (kHudDesignWidth - 1590) * hudScale,
              top: (14 + 42) * hudScale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildTransitionPanel(),
                  const SizedBox(height: 6),
                  _buildEffectPanel(),
                  const SizedBox(height: 6),
                  _buildModalPanel(),
                ],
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
              top: 196,
              child: _buildCameraPanel(),
            ),
          // 可召唤 / 可发动提醒：右下角，避开右上角调试面板与左下角 HUD。
          if (_gpuReady)
            Positioned(
              right: 22,
              bottom: 16,
              child: _buildSummonPanel(),
            ),
          // 随机判定揭示（抛硬币/掷骰子/随机选中/猜拳结果，只展示不拦截点击）。
          Consumer(
            builder: (context, ref, _) {
              // 揭示层是纯组件：事件/序号/归属在这里订阅后注入。
              final event = ref.watch(randomEventProvider.select((s) => s.event));
              return RandomEventOverlay(
                event: event,
                tick: ref.watch(randomEventProvider.select((s) => s.tick)),
                isSelf:
                    event != null &&
                    event.player ==
                        ref.watch(duelBoardProvider.select((b) => b.myController)),
              );
            },
          ),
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
    ProviderScope.containerOf(ctx, listen: false)
        .read(inspectorProvider.notifier)
        .applyInspect(code, null);
  }

  /// 左下角一行点击读数：命中结果 / 菜单异常。
  Widget _buildTapReadout() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '点击: ' + _tapInfo,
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
    return names[code] ?? ('#' + code.toString());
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
        label: '连锁 CL ' + (_mockChainOn ? '清除' : '+1'),
        onTap: _toggleMockChain,
      ),
    );
    entries.add(
      ActionMenuEntry(
        label: '可召唤提醒 ' + (_remindSummon ? '关' : '开'),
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
    for (final key in const ['0_4_0', '0_4_1', '1_4_0']) {
      _game.zoneGrid.setChainSequence(key, _mockChainOn ? 1 : null);
    }
  }

  static bool _isFacedownMock(FieldCard card) =>
      card.position & POS_FACEDOWN_DEFENSE != 0;

  void _flipMockCard(String zoneKey) {
    final card = _mockCards[zoneKey];
    if (card == null) return;
    final next = Map.of(_mockCards)
      ..[zoneKey] = FieldCard(
        code: card.code,
        controller: card.controller,
        zone: card.zone,
        sequence: card.sequence,
        position: _isFacedownMock(card)
            ? POS_FACEUP_ATTACK
            : POS_FACEDOWN_DEFENSE,
        overlayCount: card.overlayCount,
      );
    _mockCards
      ..clear()
      ..addAll(next);
    _game.zoneGrid.applySnapshot(next, stackCounts: _stackCounts);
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
        _PreviewButton(
          label: '视角 ←',
          onTap: () => _game.orbit.yawBy(-0.2),
        ),
        _PreviewButton(
          label: '视角 →',
          onTap: () => _game.orbit.yawBy(0.2),
        ),
        _PreviewButton(
          label: '视角 ↑',
          onTap: () => _game.orbit.pitchBy(0.12),
        ),
        _PreviewButton(
          label: '视角 ↓',
          onTap: () => _game.orbit.pitchBy(-0.12),
        ),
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

  /// 右下角「可召唤 / 可发动提醒」：可召唤（手牌 + 额外卡组 + EMZ）
  /// 与可发动（场地 / 魔陷 / 墓地 / 除外 / EMZ）两个独立开关，
  /// 结构与右上角转场面板一致（标题条折叠展开）。
  Widget _buildSummonPanel() => _buildCompactPanel(
    title: '可召唤 / 可发动提醒',
    icon: Icons.notifications_active_outlined,
    expanded: _showSummonPanel,
    onToggle: () => setState(() => _showSummonPanel = !_showSummonPanel),
    actions: _summonActions(),
  );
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
    void show(
      SelectPrompt prompt, {
      String? hint,
      bool cancelable = true,
    }) {
      if (hint != null) selectN.setSelectHint(hint);
      selectN.setSelect(prompt, 0, cancelable: cancelable);
    }
    return [
      _DebugAction(
        label: '是否 / 效果确认',
        shortLabel: '是否',
        onTap: () => show(
          const EffectYnPrompt(),
          hint: '演示：是否发动效果？',
        ),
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

  /// 右上角紧凑调试面板：转场 / 卡片效果共用同一套布局。
  Widget _buildCompactPanel({
    required String title,
    required IconData icon,
    required bool expanded,
    required VoidCallback onToggle,
    required List<_DebugAction> actions,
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
                    width: 34,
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
        _PreviewButton(
          label: '手牌 −1',
          onTap: () => _changeHandCount(-1),
        ),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
          ),
          textStyle: const TextStyle(fontSize: 11, height: 1.1),
        ),
        onPressed: onTap,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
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
FieldCard _mockCard(
  String key,
  int code,
  int position, {
  int overlay = 0,
}) {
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
