import 'package:biz/widgets/duel_session.dart';
import '../../lobby/widgets/invite_dialog.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/states/action_menu_state.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/util/idle_hint.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/cyber_palette.dart';
import '../../theme/hud_theme.dart';
import '../../widgets/room_layout.dart';
import '../field_interaction.dart';
import '../../widgets/astral_frame.dart';
import '../components/phase_rail/phase_rail_geometry.dart';

class FieldScore extends ConsumerWidget {
  const FieldScore({super.key, required this.self, required this.players});
  final bool self;
  final List<PlayerInfo> players;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(duelRoomProvider);
    final board = ref.watch(duelBoardProvider);
    final hud = ref.watch(duelStatusProvider);
    final lp = ref.watch(duelLpProvider);
    final mine = board.myController == hud.currentPlayer;
    final duelist = room.selfType.isDuelist;
    final id = self ? board.myController : 1 - board.myController;
    final name = board.playerNameOf(
      id,
      hud.players.isEmpty ? players : hud.players,
      turnCount: hud.turnCount,
    );
    final label = duelist ? (self ? '我方' : '对方') : '玩家 ${id + 1}';
    final color = self ? HudTheme.cyan : CyberPalette.magenta;
    final active = self == mine;
    final life = self ? lp.selfLp : lp.opponentLp;
    final count = (self ? board.selfHand : board.opponentHand).length;
    return AstralFrame(
      color: color,
      highlight: active,
      cut: 12,
      padding: const EdgeInsets.fromLTRB(4, 5, 13, 6),
      child: Row(
        children: [
          DuelCrest(color: color, size: 48),
          const SizedBox(width: 3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name.isEmpty ? label : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HudTheme.body.copyWith(
                            color: active ? color : Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(Icons.style_outlined, size: 14, color: color),
                      Text(' $count', style: HudTheme.body),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: FittedBox(
                    child: Text(
                      'LP $life',
                      style: const TextStyle(
                        fontSize: 26,
                        height: 1.05,
                        fontStyle: FontStyle.italic,
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                TweenAnimationBuilder<double>(
                  tween: Tween(
                    end: lp.startLp <= 0
                        ? 0
                        : (life / lp.startLp).clamp(0.0, 1.0),
                  ),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (_, progress, _) => ColoredBox(
                    color: Colors.white12,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress,
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                color.withValues(alpha: .45),
                                color,
                                Colors.white,
                              ],
                              stops: const [0, .96, 1],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: color.withValues(alpha: .65),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FieldResponse extends ConsumerWidget {
  const FieldResponse({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(selectProvider.select((s) => s.chainResponseMode));
    final chainMultiSelect = ref.watch(
      ygoSettingsProvider.select((s) => s.chainMultiSelect),
    );
    return AstralFrame(
      child: Column(
        children: [
          const SizedBox.square(
            dimension: 44,
            child: Tooltip(
              message: '自动托管 · 暂未开放',
              child: Icon(
                Icons.smart_toy_outlined,
                color: HudTheme.textSecondary,
                size: 20,
              ),
            ),
          ),
          Expanded(
            child: Tooltip(
              message: chainMultiSelect ? '连锁多选：已开启' : '连锁多选：已关闭',
              child: IconButton(
                onPressed: () => ref
                    .read(ygoSettingsProvider.notifier)
                    .setChainMultiSelect(!chainMultiSelect),
                icon: Icon(
                  chainMultiSelect
                      ? Icons.playlist_add_check
                      : Icons.playlist_add,
                  color: chainMultiSelect
                      ? HudTheme.gold
                      : HudTheme.textSecondary,
                ),
              ),
            ),
          ),

          for (final entry in const {
            ChainResponseMode.always: '每次询问',
            ChainResponseMode.smart: '智能响应',
            ChainResponseMode.off: '不响应',
          }.entries)
            Expanded(
              child: Tooltip(
                message: entry.value,
                child: IconButton(
                  onPressed: () => ref
                      .read(selectProvider.notifier)
                      .setChainResponseMode(entry.key),
                  icon: Icon(
                    entry.key == ChainResponseMode.off
                        ? Icons.link_off
                        : entry.key == ChainResponseMode.smart
                        ? Icons.auto_awesome
                        : Icons.link,
                    color: mode == entry.key
                        ? HudTheme.gold
                        : HudTheme.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class FieldRail extends ConsumerWidget {
  const FieldRail({super.key, required this.input});
  final FieldInteraction input;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(duelStatusProvider);
    final mine =
        ref.watch(duelBoardProvider.select((s) => s.myController)) ==
        hud.currentPlayer;
    final duelist = ref.watch(
      duelRoomProvider.select((r) => r.selfType.isDuelist),
    );
    final generation = ref.watch(selectProvider.select((s) => s.generation));
    final actions = ref.watch(phaseActionsProvider);
    final active = PhaseRailGeometry.indexOf(hud.phase);
    final accent = mine ? HudTheme.cyan : CyberPalette.magenta;
    Widget step(int i) {
      final current = i == active;
      final available =
          duelist &&
          mine &&
          i > active &&
          actions.any((a) => a.kind == FieldInteraction.phaseKind(i));
      final phase = PhaseRailGeometry.phases[i];
      final color = current
          ? HudTheme.gold
          : available
          ? accent
          : CyberPalette.panelBorder;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(1.5),
          child: Semantics(
            selected: current,
            button: available,
            child: AstralFrame(
              cut: 6,
              color: color,
              highlight: current || available,
              child: InkWell(
                key: ValueKey('rail-${phase.name}-$generation'),
                onTap: available ? () => input.phase(i, generation) : null,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: current || available ? 14 : 0,
                          ),
                          child: Text(
                            phase.name.toUpperCase(),
                            style: HudTheme.title.copyWith(
                              fontSize: 17,
                              fontStyle: FontStyle.italic,
                              color: current || available
                                  ? color
                                  : HudTheme.textSecondary,
                            ),
                          ),
                        ),
                        if (current || available)
                          Positioned(
                            left: 2,
                            top: 0,
                            bottom: 0,
                            child: Center(
                              child: Icon(
                                current ? Icons.diamond : Icons.play_arrow,
                                size: 12,
                                color: color,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: AstralFrame(
            cut: 8,
            color: accent,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'TURN',
                      style: HudTheme.caption.copyWith(
                        letterSpacing: 2,
                        fontSize: 10,
                        height: 1.1,
                        color: accent,
                      ),
                    ),
                    Text(
                      hud.turnCount.toString().padLeft(2, '0'),
                      style: HudTheme.title.copyWith(
                        fontSize: 20,
                        height: 1.08,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (int i = 0; i < PhaseRailGeometry.phases.length; i++) step(i),
      ],
    );
  }
}

enum RoomTool { settings, camera, effects, surrender, exit }

class FieldTools extends StatelessWidget {
  const FieldTools({
    super.key,
    required this.input,
    required this.panel,
    required this.compact,
    required this.duelist,
    required this.camera,
    required this.effects,
    required this.onTool,
    this.communication = false,
  });
  final bool communication;
  final FieldInteraction input;
  final FieldPanel panel;
  final bool duelist, effects, compact;
  final String? camera;
  final ValueChanged<RoomTool> onTool;

  @override
  Widget build(BuildContext context) {
    Widget button(String tip, IconData icon, FieldPanel target) =>
        SizedBox.square(
          dimension: 44,
          child: IconButton(
            key: ValueKey('duel-${target.name}-button'),
            tooltip: tip,
            onPressed: () =>
                input.showPanel(panel == target ? FieldPanel.closed : target),
            icon: Icon(
              icon,
              size: 20,
              color: panel == target ? HudTheme.cyan : HudTheme.textPrimary,
            ),
          ),
        );
    if (communication) {
      return AstralFrame(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 44,
              child: IconButton(
                tooltip: input.danmaku ? '关闭弹幕' : '开启弹幕',
                onPressed: input.toggleDanmaku,
                icon: Icon(
                  input.danmaku
                      ? Icons.subtitles
                      : Icons.subtitles_off_outlined,
                  size: 20,
                  color: input.danmaku ? HudTheme.cyan : HudTheme.textPrimary,
                ),
              ),
            ),
            button('决斗日志', Icons.history_edu, FieldPanel.log),
            TextFieldTapRegion(
              child: button('聊天', Icons.forum_outlined, FieldPanel.chat),
            ),
          ],
        ),
      );
    }
    return AstralFrame(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(dimension: 44, child: ObserverButton()),
            const SizedBox.square(
              dimension: 44,
              child: FieldShareButton(
                color: HudTheme.textPrimary,
                open: showInviteDialog,
              ),
            ),
            SizedBox.square(
              dimension: 44,
              child: IconButton(
                tooltip: '设置',
                onPressed: () => onTool(RoomTool.settings),
                icon: const Icon(
                  Icons.settings_outlined,
                  size: 20,
                  color: HudTheme.textPrimary,
                ),
              ),
            ),
            if (duelist)
              SizedBox.square(
                dimension: 44,
                child: IconButton(
                  tooltip: '投降',
                  onPressed: () => onTool(RoomTool.surrender),
                  icon: const Icon(
                    Icons.flag_outlined,
                    color: HudTheme.danger,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 操作条只读当前题面，替代会遮住卡图、跟随手牌移动的浮动菜单。
class FieldCommands extends ConsumerWidget {
  const FieldCommands({super.key, required this.input});
  final FieldInteraction input;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(selectProvider);
    final generation = state.generation;
    final prompt = state.currentSelect;
    final mode = ref.watch(selectPromptModeProvider);
    final duelist = ref.watch(
      duelRoomProvider.select((r) => r.selfType.isDuelist),
    );
    final owner = ref.watch(actionMenuProvider);
    if (owner == null && mode == SelectPromptMode.none) {
      return const SizedBox.shrink();
    }
    final inline = mode == SelectPromptMode.inline;
    final place = mode == SelectPromptMode.place;
    final entries = !duelist || mode != SelectPromptMode.none
        ? const <ActionMenuEntry>[]
        : switch (owner) {
            HandMenu() => ref.watch(handActionMenuProvider),
            FieldMenu() => ref.watch(fieldActionMenuProvider),
            _ => ref.watch(phaseActionMenuProvider),
          };
    final cancel = inline
        ? prompt?.cancelLabel(cancelable: state.cancelable)
        : null;
    final hint = !duelist
        ? '观战中 · 点击查看卡片'
        : place
        ? '请选择放置区域（可选 ${state.placeTargetFieldKeys.length} 处）'
        : inline
        ? state.selectHint
        : owner != null
        ? '选择卡片操作'
        : idleActionHint(state) ?? (state.hasBattleCommand ? '点击怪兽选择攻击' : '');
    Widget button(
      String text,
      VoidCallback? action, {
      bool primary = false,
    }) => FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(56, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: BeveledRectangleBorder(borderRadius: BorderRadius.circular(4)),
        foregroundColor: primary ? HudTheme.bgDeep : HudTheme.textPrimary,
        backgroundColor: primary ? CyberPalette.acid : CyberPalette.cyanDeep,
      ),
      onPressed: action,
      child: Text(text, style: const TextStyle(fontSize: 13)),
    );
    final buttons = <Widget>[
      if (owner != null && owner is! HandMenu)
        IconButton(
          tooltip: '取消操作',
          onPressed: input.closeCards,
          icon: const Icon(Icons.close, color: HudTheme.textPrimary),
        ),
      for (final entry in entries)
        button(
          entry.label,
          () => input.execute(entry, generation, owner),
          primary: owner != null && entry == entries.first,
        ),
      if (cancel != null && duelist)
        button(cancel, () => input.answer(generation, cancel: true)),
      if (duelist &&
          inline &&
          prompt != null &&
          (prompt.needsFinishAction || prompt.needsConfirmAction))
        button(
          prompt.needsFinishAction ? '完成' : '确认',
          state.inlineSelectCanConfirm ? () => input.answer(generation) : null,
          primary: true,
        ),
    ];
    final shortHint = buttons.isEmpty ? hint : hint.split('——').first.trim();
    final text = Semantics(
      liveRegion: true,
      child: Tooltip(
        message: hint,
        child: Text(
          shortHint,
          key: ValueKey(place ? 'select-place-hint' : 'idle-action-hint'),
          maxLines: buttons.isEmpty ? 2 : 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: HudTheme.body.copyWith(
            color: place || inline ? CyberPalette.acid : CyberPalette.fieldText,
          ),
        ),
      ),
    );
    final cardMenu = owner is HandMenu || owner is FieldMenu;
    return Align(
      alignment: cardMenu ? Alignment.bottomCenter : Alignment.bottomRight,
      child: AstralFrame(
        color: buttons.isEmpty ? CyberPalette.panelBorder : HudTheme.gold,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Center(
                widthFactor: cardMenu ? 1 : null,
                heightFactor: 1,
                child: text,
              ),
            ),
            if (buttons.isNotEmpty)
              SizedBox(
                height: 46,
                child: RoomReveal(
                  key: ValueKey((generation, owner)),
                  child: SingleChildScrollView(
                    primary: false,
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 5,
                      mainAxisSize: MainAxisSize.min,
                      children: buttons,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
