/// 好友对战页签：4 个模式 rail + 规则面板（408 环境规则固定，只读面板）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import '../../config/servers.dart';

import 'package:ygo_settings/theme/duel_sound.dart';
import '../util/room_rules.dart';
import '../util/room_launch.dart';
import '../models/mode_models.dart';
import '../widgets/floating_cards.dart';
import '../widgets/mode_rail.dart';
import '../widgets/match_dial.dart';
import '../models/rule_rows.dart';
import '../widgets/room_rule_panel.dart';

/// 408 环境规则由服务端锁定：面板只展示、不提供修改。
const List<(String, String)> _rules408 = [
  ('大师规则', '大师规则2020'),
  ('额外怪兽区', '不适用'),
  ('初始 LP', '8000'),
  ('初始手牌', '5 张'),
  ('卡池', '前四期'),
  ('禁限卡表', '2006.3'),
  ('效果文本', '改订前'),
];

/// 408 环境说明（面板标题旁 ? 查看）。
const String _env408Tooltip =
    '408 环境说明\n'
    '• 采用 2006 年 3 月禁限卡表、第 1～4 期卡池与改订前效果文本的复古决斗环境。\n'
    '• 使用大师规则2020（MR5），不设额外怪兽区。\n'
    '• 规则由服务端固定，不可修改。';

class FriendTab extends ConsumerStatefulWidget {
  const FriendTab({super.key});

  @override
  ConsumerState<FriendTab> createState() => _FriendTabState();
}

class _FriendTabState extends ConsumerState<FriendTab> {
  late final DuelModeTab _tab = DuelModes.tabs[1];

  int _selected = DuelModes.tabs[1].defaultIndex;
  RoomRuleConfig _config = const RoomRuleConfig();
  bool _busy = false;

  DuelModeEntry get _entry => _tab.entries[_selected];

  @override
  void initState() {
    super.initState();
    final current = ModeSelection.instance.current;
    final index = _tab.entries.indexWhere((e) => identical(e, current));
    if (index >= 0) _selected = index;
    _config = ModeSelection.instance
        .configFor(_entry)
        .copyWith(
          mode: _entry.id == 'friend-tag'
              ? 2
              : _entry.id == 'friend-match'
              ? 1
              : 0,
        );
  }

  void _selectEntry(int index) {
    if (index == _selected) return;
    DuelSounds.tabSwitch();
    setState(() {
      _selected = index;
      _config = ModeSelection.instance
          .configFor(_entry)
          .copyWith(
            mode: _entry.id == 'friend-tag'
                ? 2
                : _entry.id == 'friend-match'
                ? 1
                : 0,
          );
    });
    ModeSelection.instance.select(_entry);
  }

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    try {
      await ref.read(ygoSettingsProvider.notifier).ensureLoaded();
      if (!mounted) return;
      final env = _entry.id == 'friend-408'
          ? DuelEnvironment.env408
          : communityEnvironment(ref.read(ygoSettingsProvider).duelServer);
      final mode = switch (_entry.id) {
        'friend-tag' => 2, // 双打 2v2
        'friend-match' => 1, // 三局两胜
        _ => 0, // 单局
      };
      ModeSelection.instance.rememberRoom(_entry, _config.copyWith(mode: mode));
      await ModeSelection.instance.saved;
      if (!mounted) return;
      await createRoom(
        context,
        env: env,
        config: _config.copyWith(mode: mode),
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final is408 = _entry.id == 'friend-408';
    final server = ref.watch(ygoSettingsProvider).effectiveDuelServer;
    final env = server == DuelServerPreference.koishi
        ? DuelEnvironment.koishi
        : DuelEnvironment.mercury233;
    // 统一 banlist 后两服下标含义不同，切服时回到该服默认选项。
    ref.listen(
      ygoSettingsProvider.select((settings) => settings.effectiveDuelServer),
      (previous, next) {
        if (previous == null || previous == next) return;
        setState(() => _config = _config.copyWith(banlist: 0));
      },
    );
    return Stack(
      children: [
        ModeRail(
          entries: _tab.entries,
          selected: _selected,
          onSelect: _selectEntry,
        ),
        ...floatingCards(),
        MatchDial(
          title: '创建房间',
          info: is408 ? '408 特殊规则 · 创建房间' : '${server.label} · 邀请好友',
          hint: '点击创建房间',
          onTap: _run,
        ),
        if (is408)
          // 408 规则由服务端锁定：只读行（options 只有一个值、无回调）。
          RoomRulePanel(
            title: '408 固定规则',
            titleTooltip: _env408Tooltip,
            rows: [
              for (final rule in _rules408)
                RuleRowSpec(
                  key: rule.$1,
                  label: rule.$1,
                  options: [rule.$2],
                  selected: 0,
                ),
            ],
            note: '规则由环境锁定 · 不可修改',
            height: 36 + _rules408.length * 24 + 24,
          )
        else
          RoomRulePanel(
            title: '规则设置',
            rows: [
              cardRuleRow(_config, (v) => setState(() => _config = v)),
              ...baseRuleRows(
                _config,
                (v) => setState(() => _config = v),
                includeCardRule: false,
              ),
              banlistRow(
                _config,
                (v) => setState(() => _config = v),
                communityBanlistLabels(env),
              ),
            ],
            checks: [
              RuleCheckSpec(
                key: 'noCheck',
                label: '不检查卡组',
                value: _config.noCheck,
                onChanged: (v) =>
                    setState(() => _config = _config.copyWith(noCheck: v)),
              ),
              RuleCheckSpec(
                key: 'noShuffle',
                label: '不切洗卡组',
                value: _config.noShuffle,
                onChanged: (v) =>
                    setState(() => _config = _config.copyWith(noShuffle: v)),
              ),
            ],
            collapsed: _config.collapsed,
            onToggleCollapsed: () => setState(
              () => _config = _config.copyWith(collapsed: !_config.collapsed),
            ),
            checksTop: 232,
          ),
      ],
    );
  }
}
