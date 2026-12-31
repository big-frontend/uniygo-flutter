import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'cards.dart';
import 'circuit.dart';
import 'field.dart';
import 'hud.dart';
import 'kit.dart';
import 'panels.dart';
import 'pile_tray.dart';
import 'ride_audio.dart';
import 'riding_window.dart';
import 'scenario.dart';

/// Offline R2 preview. No room connection, recording or global settings.
class RidingDuelPage extends StatefulWidget {
  const RidingDuelPage({super.key, this.soundEnabled = true});

  /// The host's master switch takes precedence over the preview menu.
  final bool soundEnabled;

  @override
  State<RidingDuelPage> createState() => _RidingDuelPageState();
}

class _RidingDuelPageState extends State<RidingDuelPage> {
  RidingScenario _game = RidingScenario(full: true);
  bool _menu = false;
  RideCard? _summon, _selected;
  int? _set, _attacker = 2, _target;
  StackId? _pile;
  (int, int)? _pulse;
  PageStorageBucket _positions = PageStorageBucket();
  CardInfo? _hover, _pinned;
  bool _motion = true;
  final _audio = RideAudio();
  bool _muted = false;

  void _sound(RideCue cue) {
    if (widget.soundEnabled && !_muted) _audio.play(cue);
  }

  void _toggleSound() {
    setState(() => _muted = !_muted);
    if (_muted) {
      _audio.stop();
    } else {
      _sound(RideCue.select);
    }
  }

  @override
  void didUpdateWidget(RidingDuelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.soundEnabled && oldWidget.soundEnabled) _audio.stop();
  }

  @override
  void dispose() {
    _audio.dispose();
    super.dispose();
  }

  void _reset({bool swap = false}) => setState(() {
    _audio.stop();
    _pulse = null;
    _positions = PageStorageBucket();
    _game = RidingScenario(full: swap ? !_game.full : _game.full);
    _selected = _game.full ? null : RideCard.knight;
    _attacker = _game.full ? 2 : null;
    _target = _set = null;
    _pile = null;
    _pinned = _hover = null;
    _menu = false;
    _summon = null;
  });

  void _clearInspection() {
    _pile = null;
    _pinned = _hover = null;
  }

  void _inspect(CardInfo? info) {
    if (mounted && info != _hover) setState(() => _hover = info);
  }

  void _pick(bool rival, int i, bool back, CardInfo info) {
    setState(() {
      _pinned = info;
      if (_game.phase == RidePhase.main) {
        _set = back && !rival ? i : null;
        _selected = null;
        _attacker = !back && !rival ? i : null;
        _target = !back && rival ? i : null;
      } else if (!back) {
        if (rival && _game.canTarget(i)) _target = i;
        if (!rival && _game.canStrike(i)) _attacker = i;
      }
    });
    _sound(RideCue.select);
  }

  void _activate() {
    if (_set == null || !_game.activateSet(_set!)) return;
    setState(() {
      _clearInspection();
      _set = null;
      _attacker = 2;
    });
    _sound(RideCue.boost);
  }

  void _play(RideCard card) {
    if (_summon != null || !_game.play(card)) return;
    _sound(switch (card) {
      RideCard.knight => RideCue.synchro,
      RideCard.panther => RideCue.summon,
      RideCard.boost => RideCue.boost,
      RideCard.repair => RideCue.recover,
      RideCard.falcon || RideCard.dragon => RideCue.effect,
    });
    setState(() {
      _clearInspection();
      _summon = card.summonTarget;
      _selected =
          _game.hand.where((c) => _game.blockedReason(c) == null).firstOrNull ??
          _game.hand.firstOrNull;
    });
  }

  void _enterBattle() {
    if (_game.phase != RidePhase.main) return;
    setState(() {
      _clearInspection();
      _game.enterBattle();
      _selected = null;
      _set = null;
      if (_game.full) {
        _attacker = _game.canStrike(_attacker ?? 2)
            ? (_attacker ?? 2)
            : _game.attackers.firstOrNull;
        _target ??= 1;
      }
    });
    _sound(RideCue.battle);
  }

  void _attack() {
    if (_game.phase != RidePhase.battle) return;
    if (_game.full) {
      if (!_game.strike(_attacker ?? -1, _target ?? -1)) return;
      _pulse = (_attacker!, _target!);
    } else {
      _game.attackAll();
    }
    setState(() {
      _clearInspection();
      _attacker = _game.attackers.firstOrNull;
      _target = null;
    });
    _sound(_game.won ? RideCue.win : RideCue.strike);
  }

  bool get _overlay => _menu || _summon != null || _pile != null;
  void _dismiss() => setState(() {
    if (_menu) {
      _menu = false;
    } else if (_summon != null) {
      _summon = null;
    } else if (_pile != null) {
      _clearInspection();
    }
  });

  CardInfo get _inspection {
    if (_selected case final card?) {
      return (card: card, origin: '我方手牌', bonus: 0);
    }
    if (_set case final i?) {
      return (card: RideCard.boost, origin: '我方盖卡  /  第 ${i + 1} 列', bonus: 0);
    }
    final column = _attacker ?? _game.me.monsters.indexWhere((c) => c != null);
    if (column < 0) return (card: null, origin: '我方场上', bonus: 0);
    return (
      card: _game.me.monsters[column],
      origin: '我方怪兽  /  第 ${column + 1} 列',
      bonus: _game.bonus,
    );
  }

  Widget _actions() {
    if (_pile != null) {
      return RideButton(
        '返回手牌',
        icon: Icons.keyboard_return_rounded,
        onTap: _dismiss,
      );
    }
    if (_game.phase == RidePhase.battle) {
      if (!_game.full) {
        return Column(
          children: [
            Text('预计直接伤害  ${_game.attack}', style: type(21)),
            const SizedBox(height: 16),
            RideButton('全员攻击', primary: true, onTap: _attack),
          ],
        );
      }
      final from = _attacker, to = _target;
      String hint = '选择攻击目标';
      if (from != null && to != null) {
        final delta = _game.margin(from, to);
        hint = delta < 0
            ? '我方将承受  ${-delta}'
            : '预计伤害  ${_game.opponent.guards.contains(to) ? 0 : delta}';
      }
      return Column(
        children: [
          Text(hint, style: type(21, color: amber)),
          const SizedBox(height: 16),
          RideButton(
            '宣言攻击',
            primary: true,
            onTap: to != null && from != null ? _attack : null,
          ),
        ],
      );
    }
    final canPlay =
        _selected != null && _game.blockedReason(_selected!) == null;
    final canFlip = _set != null && _game.spc >= 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_selected case final card?)
          RideButton(
            _game.blockedReason(card) ?? card.action,
            primary: true,
            onTap: canPlay ? () => _play(card) : null,
          )
        else if (_set != null)
          RideButton(
            canFlip ? '发动盖卡' : '需要 4 SPC',
            primary: true,
            onTap: canFlip ? _activate : null,
          )
        else
          Center(
            child: Text('选择手牌或我方盖卡', style: type(18, color: silver)),
          ),
        const SizedBox(height: 16),
        RideButton('进入战斗', primary: !canPlay && !canFlip, onTap: _enterBattle),
      ],
    );
  }

  Widget _bottom() {
    if (_pile case final id?) {
      return PageStorage(
        bucket: _positions,
        child: PileTray(
          key: PageStorageKey(id),
          field: _game.side(id.rival),
          pile: id.pile,
          onHover: _inspect,
          onSelect: (info) => setState(() => _pinned = info),
          close: _dismiss,
        ),
      );
    }
    return RideHand(
      hand: _game.hand,
      selection: _selected,
      onInspect: (card) =>
          setState(() => _pinned = (card: card, origin: '我方手牌', bonus: 0)),
      onHover: (card) => _inspect(
        card == null ? null : (card: card, origin: '我方手牌', bonus: 0),
      ),
      onSelect: (card) {
        setState(() {
          _pinned = (card: card, origin: '我方手牌', bonus: 0);
          if (_game.phase == RidePhase.main) {
            _selected = card;
            _set = _attacker = _target = null;
          }
        });
        _sound(RideCue.select);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion && !MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: !_overlay,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _dismiss();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _overlay
              ? _dismiss
              : () => setState(() => _menu = true),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: ink,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final scale = math.min(
                    box.maxWidth / 1920,
                    box.maxHeight / 1080,
                  );
                  if (scale <= 0) return const SizedBox.shrink();
                  final w = box.maxWidth / scale, h = box.maxHeight / scale;
                  return SizedBox.expand(
                    child: FittedBox(
                      child: SizedBox(
                        width: w,
                        height: h,
                        child: RidingWindow(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Circuit(
                                speed: _game.speed,
                                summon: _summon,
                                dragon:
                                    _summon == null &&
                                    _game.field.contains(RideCard.dragon),
                                knight:
                                    _summon == null &&
                                    _game.opponent.monsters.contains(
                                      RideCard.knight,
                                    ),
                                motion:
                                    motion &&
                                    !_menu &&
                                    _game.phase != RidePhase.result,
                              ),
                              const IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0x99041025),
                                        Colors.transparent,
                                        Colors.transparent,
                                        Color(0x99041025),
                                      ],
                                      stops: [0, .26, .74, 1],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 32,
                                top: 18,
                                child: RiderHud(
                                  life: _game.life,
                                  counters: _game.spc,
                                  hand: _game.hand.length,
                                  grave: _game.grave.length,
                                  deck: _game.full ? 10 : 34,
                                ),
                              ),
                              Positioned(
                                right: 32,
                                top: 18,
                                child: RiderHud(
                                  rival: true,
                                  life: _game.rivalLife,
                                  counters: 4,
                                  hand: 4,
                                  grave: _game.opponent.grave.length,
                                  deck: _game.full ? 11 : 33,
                                ),
                              ),
                              Align(
                                alignment: Alignment.topCenter,
                                child: PhaseHud(_game.phase),
                              ),
                              if (_summon case final monster?)
                                _SummonBanner(
                                  card: monster,
                                  onContinue: _dismiss,
                                )
                              else if (_game.phase == RidePhase.result)
                                _Result(game: _game, restart: _reset)
                              else ...[
                                Positioned(
                                  left: 32,
                                  top: 176,
                                  bottom: 244,
                                  width: 300,
                                  child: Inspector(
                                    _hover ?? _pinned ?? _inspection,
                                  ),
                                ),
                                Positioned(
                                  right: 32,
                                  top: 176,
                                  bottom: 244,
                                  width: 292,
                                  child: RideSidebar(
                                    game: _game,
                                    open: _pile,
                                    onPile: (id) {
                                      setState(() {
                                        _pile = _pile == id ? null : id;
                                        _hover = _pinned = null;
                                      });
                                      _sound(RideCue.select);
                                    },
                                  ),
                                ),
                                for (final column in [1, 3])
                                  Positioned(
                                    left: Formation.centerX(w, column) - 33,
                                    top:
                                        Formation.top +
                                        Formation.centerOffset +
                                        58,
                                    width: 66,
                                    height: 27,
                                    child: IgnorePointer(
                                      child: Plate(
                                        cut: 7,
                                        color: const Color(0x9f091425),
                                        child: Center(
                                          child: Text(
                                            'EX',
                                            style: number(15, silver),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                for (final rival in [true, false])
                                  Positioned(
                                    left: (w - Formation.width) / 2,
                                    top: rival ? Formation.top : null,
                                    bottom: rival ? null : Formation.bottom,
                                    child: Formation(
                                      game: _game,
                                      rival: rival,
                                      selected: rival ? _target : _attacker,
                                      selectedSet: _set,
                                      onHover: _inspect,
                                      onInspect: (info) =>
                                          setState(() => _pinned = info),
                                      onPick: (i, back, info) =>
                                          _pick(rival, i, back, info),
                                    ),
                                  ),
                                Positioned(
                                  left: 46,
                                  bottom: 125,
                                  child: SpeedHud(_game.speed),
                                ),
                                Positioned(
                                  left: 32,
                                  bottom: 36,
                                  width: 248,
                                  child: RideButton(
                                    '菜单',
                                    icon: Icons.menu_rounded,
                                    onTap: () => setState(() => _menu = true),
                                  ),
                                ),
                                Positioned(
                                  left: w / 2 - 600,
                                  bottom: 8,
                                  width: 1200,
                                  height: 234,
                                  child: _bottom(),
                                ),
                                Positioned(
                                  right: 36,
                                  bottom: 42,
                                  width: 278,
                                  child: _actions(),
                                ),
                              ],
                              if (_pulse case final hit?
                                  when motion &&
                                      _game.phase != RidePhase.result)
                                IgnorePointer(
                                  child: TweenAnimationBuilder<double>(
                                    key: ValueKey(hit),
                                    duration: const Duration(milliseconds: 620),
                                    tween: Tween(begin: 0, end: 1),
                                    onEnd: () => setState(() => _pulse = null),
                                    builder: (_, t, _) => CustomPaint(
                                      painter: StrikePulse(hit.$1, hit.$2, t),
                                    ),
                                  ),
                                ),
                              if (_menu)
                                RideDialog(
                                  game: _game,
                                  close: _dismiss,
                                  restart: _reset,
                                  switchGame: () => _reset(swap: true),
                                  motion: motion,
                                  sound: widget.soundEnabled && !_muted,
                                  toggleSound: widget.soundEnabled
                                      ? _toggleSound
                                      : null,
                                  toggleMotion: () =>
                                      setState(() => _motion = !_motion),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummonBanner extends StatelessWidget {
  const _SummonBanner({required this.card, required this.onContinue});
  final RideCard card;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Align(
        alignment: const Alignment(0, .87),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              card == RideCard.dragon
                  ? '同 调 召 唤    /    SYNCHRO'
                  : '特 殊 召 唤    /    SPECIAL',
              style: number(20, ice).copyWith(letterSpacing: 3),
            ),
            const SizedBox(height: 8),
            Text(
              card.title,
              style: type(47, tracking: 6, weight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            Text(
              '★ ${card.level}     ATK  ${card.atk}     DEF  ${card.def}',
              style: number(23),
            ),
          ],
        ),
      ),
      Positioned(
        right: 30,
        bottom: 30,
        child: RideButton(
          '继续决斗',
          width: 216,
          primary: true,
          height: 74,
          onTap: onContinue,
        ),
      ),
    ],
  );
}

class _Result extends StatelessWidget {
  const _Result({required this.game, required this.restart});
  final RidingScenario game;
  final VoidCallback restart;
  @override
  Widget build(BuildContext context) {
    final win = game.rivalLife == 0;
    return ColoredBox(
      color: Colors.black54,
      child: Center(
        child: Plate(
          edge: win ? ice : amber,
          cut: 30,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 72, vertical: 42),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  game.full ? 'R2    /    满场挑战' : 'R2    /    单回合挑战',
                  style: type(19, color: win ? ice : amber, tracking: 2),
                ),
                const SizedBox(height: 18),
                Text(win ? '挑战成功' : '挑战未完成', style: type(44, tracking: 4)),
                const SizedBox(height: 16),
                Text(
                  '累计伤害  ${game.damageDealt}    ·    对方剩余  ${game.rivalLife} LP',
                  style: type(21, color: silver),
                ),
                const SizedBox(height: 30),
                RideButton('重新挑战', width: 236, primary: true, onTap: restart),
                if (Navigator.canPop(context)) ...[
                  const SizedBox(height: 12),
                  RideButton(
                    '退出预览',
                    width: 236,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
