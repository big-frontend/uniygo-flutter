import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duel_room3/field/models/field_layout.dart';
import 'package:duel_room3/field/models/hud_phase.dart';
import 'package:duel_room3/field/models/standee_state.dart';
import 'package:duel_room3/field/models/summon_fx.dart';
import 'package:duel_room3/field/widgets/duel_hud_layer.dart';
import 'package:duel_room3/field/widgets/phase_banner.dart';
import 'package:duel_room3/field/duel_3d_game.dart';
import 'package:duel_room3/field/fx/chain_marker_component.dart';
import 'package:duel_room3/theme/hud_theme.dart';
import 'package:flame/game.dart';
import 'package:vector_math/vector_math.dart' hide Colors;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  late final Duel3DGame _game;

  // 一些有代表性的卡号（青眼白龙/黑魔导/电子龙等）
  static const _demoCodes = [89631139, 46986414, 70095154, 70781052, 23995346];

  bool _gpuReady = false;
  bool _autoDemoOn = false;
  bool _showDebug = false;

  /// 当前阶段：换值即重播 F03 阶段横幅（等价 `MSG_NEW_PHASE`）。
  HudPhase _phase = HudPhase.battle;

  void _nextPhase() {
    setState(() {
      _phase = HudPhase.values[(_phase.index + 1) % HudPhase.values.length];
    });
  }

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
          _playDamage();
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
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  void _seedMockField() {
    if (!mounted) return;
    _mockCards
      ..clear()
      ..addAll({
        '0_4_0': StandeeCardView(
          zoneKey: '0_4_0',
          code: _demoCodes[0],
          position: posFaceupAttack,
        ),
        '0_4_1': StandeeCardView(
          zoneKey: '0_4_1',
          code: _demoCodes[1],
          position: posFaceupAttack,
          overlayCount: 2,
        ),
        '0_8_1': StandeeCardView(
          zoneKey: '0_8_1',
          code: _demoCodes[2],
          position: posFacedownDefense,
        ),
        '1_4_0': StandeeCardView(
          zoneKey: '1_4_0',
          code: _demoCodes[3],
          position: posFaceupAttack,
        ),
        '1_4_2': StandeeCardView(
          zoneKey: '1_4_2',
          code: _demoCodes[4],
          position: posFaceupDefense,
        ),
        '1_4_6': StandeeCardView(
          zoneKey: '1_4_6',
          code: _demoCodes[0],
          position: posFaceupAttack,
        ),
      });
    _game.standees.applySnapshot(_mockCards);
  }

  /// mock 场面快照（离场演出要「少一张」，所以得自己维护一份）。
  final Map<String, StandeeCardView> _mockCards = {};

  /// 离场演出：把一张卡按设计稿 `03 动效时间轴` 第 02/04/05 行送走。
  void _playExit(StandeeExit exit) {
    final key = switch (exit) {
      StandeeExit.grave => '0_4_0',
      StandeeExit.deck => '0_4_1',
      StandeeExit.extra => '0_8_1',
    };
    if (!_mockCards.containsKey(key)) return;
    final next = Map.of(_mockCards)..remove(key);
    _game.standees.applySnapshot(next, exits: {key: exit});
    _mockCards
      ..clear()
      ..addAll(next);
  }

  void _playSummon() {
    final rng = math.Random();
    final fx = SummonFx.values[rng.nextInt(SummonFx.values.length)];
    final slot = _game.slots.firstWhere((s) => s.label == 'self_m_3');
    _game.effects.playSummonFx(slot.center, fx);
    _game.cameraRig.shake(intensity: 0.1, duration: 0.3);
  }

  void _playAttack() {
    final attacker = _game.standees.at('0_4_0');
    final target = _game.standees.slotStandeeCenter('1_4_0');
    // 滑退方向要在 lunge 改位置之前定格
    final origin = _game.standees.slotStandeeCenter('0_4_0');
    if (attacker == null || target == null) return;
    attacker.lunge(target, onImpact: () {
      // 被打方滑退 220ms（设计稿第 07 行「冲刺 180 + 命中 220」）
      if (origin != null) _game.standees.at('1_4_0')?.shove(target - origin);
      _game.effects.playImpactFx(target);
      _game.cameraRig.shake(intensity: 0.22, duration: 0.4);
    });
    if (origin != null) _game.effects.playBeamFx(origin, target);
  }

  void _playDamage() {
    // 与 Duel3DBridge 的 LP 锚点保持一致，避免新机位下飘到画外。
    _game.effects.playDamageNumber(Vector3(-2.4, 0.8, -2.2), 2300);
    _game.effects.playDamageNumber(Vector3(2.4, 1.0, 2.6), 500, heal: true);
  }

  /// 连锁标记：三张卡同时入链（CL1/CL2/CL3），再点一次收链。
  final List<ChainMarkerComponent> _chainMarkers = [];

  /// 连锁标记：点一次三张卡入链（CL1/CL2/CL3），再点一次收链。
  ///
  /// 收链走 [ChainMarkerComponent.hide]（160ms 收回 = 06 行的
  /// `CHAIN_END` 复位），不要直接 removeFromParent，否则看不到收尾。
  void _playChain() {
    if (_chainMarkers.isNotEmpty) {
      for (final marker in _chainMarkers) {
        if (marker.isMounted) marker.hide();
      }
      _chainMarkers.clear();
      return;
    }
    const keys = ['0_4_0', '0_4_1', '1_4_0'];
    for (var i = 0; i < keys.length; i++) {
      final center = _game.standees.slotStandeeCenter(keys[i]);
      if (center == null) continue;
      final marker = ChainMarkerComponent(
        camera: _game.camera,
        anchor: center + Vector3(0, 0.95, 0),
      );
      _game.world.add(marker);
      marker.show(i + 1);
      _chainMarkers.add(marker);
    }
  }

  void _playShuffle() {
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
        faceCode: i == 0 ? _demoCodes[1] : null,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HudTheme.bgDeep,
      // 不加 AppBar：3D 画布必须是整块屏幕。
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_gpuReady) ...[
            GameWidget(game: _game),
            // 设计稿 F00 的 HUD 层：纯屏幕空间叠加，不参与 3D 投影。
            DuelHudLayer(phase: _phase),
            // 设计稿 F03 的 L4a 阶段横幅：压在 HUD 之上（IgnorePointer）。
            PhaseBanner(phase: _phase),
          ] else
            const Center(
              child: CircularProgressIndicator(color: HudTheme.cyan),
            ),
          // 调试按钮：平时折叠成右上角一个小按钮（HUD 的右栏下方留白处），
          // 展开后才压住 HUD（验收时先收起）。
          //
          // 展开后按钮数已经超过一屏，套一层滚动，否则底部的
          // 「阶段 +1 / 回默认机位 / 自动演示」永远点不到。
          Positioned(
            right: 22,
            top: 76,
            bottom: 12,
            child: _showDebug
                ? SingleChildScrollView(child: _buildDebugPanel())
                : Align(
                    alignment: Alignment.topRight,
                    child: _buildDebugToggle(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDebugToggle() {
    return _PreviewButton(
      label: '调试·HUD',
      onTap: () => setState(() => _showDebug = true),
    );
  }

  Widget _buildDebugPanel() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PreviewButton(
          label: '收起',
          onTap: () => setState(() => _showDebug = false),
        ),
        _PreviewButton(label: '召唤特效', onTap: _playSummon),
        _PreviewButton(label: '攻击+光束', onTap: _playAttack),
        _PreviewButton(label: '伤害/回复', onTap: _playDamage),
        _PreviewButton(label: '抽牌飞牌', onTap: _playDraw),
        _PreviewButton(label: '连锁 CL', onTap: _playChain),
        _PreviewButton(
          label: '送墓 240ms',
          onTap: () => _playExit(StandeeExit.grave),
        ),
        _PreviewButton(
          label: '回卡组 260ms',
          onTap: () => _playExit(StandeeExit.deck),
        ),
        _PreviewButton(
          label: '回额外 260ms',
          onTap: () => _playExit(StandeeExit.extra),
        ),
        _PreviewButton(label: '洗牌 280ms', onTap: _playShuffle),
        _PreviewButton(label: '场面复位', onTap: _seedMockField),
        _PreviewButton(label: '阶段 +1', onTap: _nextPhase),
        _PreviewButton(label: '回默认机位', onTap: _game.cameraRig.flyHome),
        _PreviewButton(
          label: _autoDemoOn ? '演示中 · 停' : '自动演示 · 开',
          highlight: _autoDemoOn,
          onTap: _toggleAutoDemo,
        ),
      ],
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
