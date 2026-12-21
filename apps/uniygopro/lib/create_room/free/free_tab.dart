/// 自由房间页签：环境 rail + 规则面板 + 一个圆盘动作（建房）。
library;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import '../util/banlist_util.dart';

import '../../config/servers.dart';
import 'package:ygo_settings/theme/duel_sound.dart';
import '../models/mode_models.dart';
import '../widgets/floating_cards.dart';
import '../widgets/match_dial.dart';
import '../widgets/mode_rail.dart';
import '../models/rule_rows.dart';
import '../widgets/room_rule_panel.dart';
import 'free_room_launch.dart';

class FreeTab extends ConsumerStatefulWidget {
  const FreeTab({super.key});

  @override
  ConsumerState<FreeTab> createState() => _FreeTabState();
}

class _FreeTabState extends ConsumerState<FreeTab> {
  late final DuelModeTab _tab = DuelModes.tabs[3];

  int _selected = DuelModes.tabs[3].defaultIndex;
  RoomRuleConfig _config = const RoomRuleConfig(mode: 0);
  bool _busy = false;

  List<DuelModeEntry> get _entries =>
      kIsWeb ? _tab.entries.take(2).toList() : _tab.entries;
  DuelModeEntry get _entry => _entries[_selected];
  DuelEnvironment get _env => _environmentOf(_config.env);

  @override
  void initState() {
    super.initState();
    final current = ModeSelection.instance.current;
    final index = _tab.entries.indexWhere((e) => identical(e, current));
    _selected = index == 1
        ? 1
        : (ref.read(ygoSettingsProvider).effectiveDuelServer ==
                  DuelServerPreference.koishi
              ? 0
              : 2);
    _config = RoomRuleConfig(env: _selected, mode: 0);
  }

  /// rail 序号（0=Koishi / 1=mycard / 2=mercury233）→ 决斗环境。
  DuelEnvironment _environmentOf(int index) {
    return switch (index) {
      1 => DuelEnvironment.mycard,
      2 => DuelEnvironment.mercury233,
      _ => DuelEnvironment.koishi,
    };
  }

  void _selectEntry(int index) {
    if (index == _selected) return;
    DuelSounds.tabSwitch();
    setState(() {
      _selected = index;
      _config = _config.copyWith(env: index);
    });
    if (index != 1) {
      ref
          .read(ygoSettingsProvider.notifier)
          .setDuelServer(
            index == 0
                ? DuelServerPreference.koishi
                : DuelServerPreference.mercury233,
          );
    }
    ModeSelection.instance.select(_entry);
  }

  Future<void> _dialAction() async {
    if (_busy) return;
    _busy = true;
    try {
      await createFreeRoom(context, env: _env, config: _config);
    } finally {
      _busy = false;
    }
  }

  void _applyConfig(RoomRuleConfig v) {
    setState(() {
      _config = v;
      _selected = v.env;
    });
    ModeSelection.instance.select(_entry);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      ygoSettingsProvider.select((settings) => settings.effectiveDuelServer),
      (_, server) {
        if (_selected == 1) return;
        setState(() {
          _selected = server == DuelServerPreference.koishi ? 0 : 2;
          _config = _config.copyWith(env: _selected);
        });
        ModeSelection.instance.select(_entry);
      },
    );
    return Stack(
      children: [
        FreeEnvRail(
          entries: _entries,
          selected: _selected,
          onSelect: _selectEntry,
        ),
        ...floatingCards(),
        MatchDial(
          title: '创建房间',
          info: '邀请好友 · 房主设规则',
          hint: '点击创建房间',
          onTap: _dialAction,
        ),
        RoomRulePanel(
          title: '规则设置',
          rows: [
            modeRow(
              _config,
              (v) => _applyConfig(v),
              options: const ['单局', '三局两胜'],
              values: const [0, 1],
            ),
            ...baseRuleRows(
              _config,
              (v) => _applyConfig(v),
              includeCardRule: false,
            ),
            if (_env == DuelEnvironment.koishi)
              koishiBanlistRow(_config, _applyConfig)
            else if (_env == DuelEnvironment.mercury233)
              banlistRow(
                _config,
                _applyConfig,
                BanlistUtil.getMercury233Labels(),
              ),
          ],
          checks: [
            RuleCheckSpec(
              key: 'noCheck',
              label: '不检查卡组',
              value: _config.noCheck,
              onChanged: (v) => _applyConfig(_config.copyWith(noCheck: v)),
            ),
            RuleCheckSpec(
              key: 'noShuffle',
              label: '不切洗卡组',
              value: _config.noShuffle,
              onChanged: (v) => _applyConfig(_config.copyWith(noShuffle: v)),
            ),
          ],
          collapsed: _config.collapsed,
          onToggleCollapsed: () =>
              _applyConfig(_config.copyWith(collapsed: !_config.collapsed)),
          checksTop: _env == DuelEnvironment.mycard ? 180 : 204,
          height: _env == DuelEnvironment.mycard ? 204 : 228,
        ),
      ],
    );
  }
}
