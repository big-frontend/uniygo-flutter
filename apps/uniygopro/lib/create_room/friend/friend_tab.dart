/// 好友对战页签：4 个模式 rail + 规则面板（怀旧服可切换环境）。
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
const description1103 =
    '1103 采用 2011 年 3 月 OCG 禁限表，处于同调与早期超量并存的时期。常见约定为使用截至 2011 年 8 月底发行的卡。';

const description1209 =
    '1209 采用 2012 年 9 月 OCG 禁限表，超量召唤更普及，水精鳞等主题登场。不同赛事的卡池截止日有差异，请事先约定。';

class FriendTab extends ConsumerStatefulWidget {
  const FriendTab({super.key});

  @override
  ConsumerState<FriendTab> createState() => _FriendTabState();
}

class _FriendTabState extends ConsumerState<FriendTab> {
  static const _classic = DuelModes.classicEntries;
  final _entries = [
    for (final entry in DuelModes.friendEntries)
      if (!_classic.contains(entry)) entry,
    _classic.first,
  ];

  int _selected = DuelModes.tabs[1].defaultIndex;
  RoomRuleConfig _config = const RoomRuleConfig();
  bool _busy = false;

  DuelModeEntry get _entry => _entries[_selected];

  @override
  void initState() {
    super.initState();
    final current = ModeSelection.instance.current;
    if (_classic.contains(current)) _entries.last = current;
    final index = _entries.indexWhere((e) => identical(e, current));
    if (index >= 0) _selected = index;
    _config = _savedConfig();
  }

  int get _mode => switch (_entry.id) {
    'friend-tag' => 2,
    'friend-match' => 1,
    _ => 0,
  };

  RoomRuleConfig _savedConfig() =>
      ModeSelection.instance.configFor(_entry).copyWith(mode: _mode);

  void _selectEntry(int index) {
    if (index == _selected) return;
    DuelSounds.tabSwitch();
    setState(() {
      _selected = index;
      _config = _savedConfig();
    });
    ModeSelection.instance.select(_entry);
  }

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    try {
      await ref.read(ygoSettingsProvider.notifier).ensureLoaded();
      if (!mounted) return;
      final entry = _entry;
      final config = _config.copyWith(mode: _mode);
      final env = entry.environment?.isClassic == true
          ? entry.environment!
          : communityEnvironment(ref.read(ygoSettingsProvider).duelServer);
      ModeSelection.instance.rememberRoom(entry, config);
      await ModeSelection.instance.saved;
      if (!mounted) return;
      await createRoom(
        context,
        use1209: entry.id == 'friend-1209',
        env: env,
        config: config,
      );
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final classicIndex = _classic.indexOf(_entry);
    final server = ref.watch(ygoSettingsProvider).effectiveDuelServer;
    final is1209 = _entry.id == 'friend-1209';
    final rules = switch (_entry.id) {
      'friend-1103' => const [
        ('服务器', '1103 Nexus'),
        ('禁限卡表', '2011.3.1'),
        ('禁 / 限 / 准限', '50 / 66 / 18'),
        ('卡池截止', '2011.8.31'),
      ],
      'friend-1209' => [
        ('社区服', server.label),
        ('大师规则', '大师规则 2'),
        ('禁限卡表', '2012.9.1'),
        ('禁 / 限 / 准限', '56 / 61 / 28'),
        ('卡池', '双方约定'),
      ],
      _ => _rules408,
    };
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
          entries: _entries,
          selected: _selected,
          onSelect: _selectEntry,
        ),
        ...floatingCards(),
        MatchDial(
          title: '创建房间',
          info: classicIndex >= 0
              ? '${_entry.rightText} 特殊规则 · 创建房间'
              : '${server.label} · 邀请好友',
          hint: '点击创建房间',
          onTap: _run,
        ),
        if (classicIndex >= 0)
          RoomRulePanel(
            title: '${_entry.rightText} 固定规则',
            titleTooltip: switch (_entry.id) {
              'friend-1103' =>
                '1103 环境说明\n${description1103}\n联机使用 Nexus 专服，实际卡池和裁定以专服为准。',
              'friend-1209' =>
                '1209 环境说明\n${description1209}\n社区服使用现行卡片脚本，入房后请核对禁限表和大师规则。',
              _ => _env408Tooltip,
            },
            rows: [
              RuleRowSpec(
                key: 'classicEnvironment',
                label: '环境',
                options: [for (final entry in _classic) entry.subtitle],
                selected: classicIndex,
                onSelected: (index) {
                  setState(() {
                    _entries.last = _classic[index];
                    _config = _savedConfig();
                  });
                  ModeSelection.instance.select(_entry);
                },
              ),
              for (final rule in rules)
                RuleRowSpec(
                  key: rule.$1,
                  label: rule.$1,
                  options: [rule.$2],
                  selected: 0,
                ),
            ],
            note: is1209 ? '社区服模拟 · 入房后请核对规则' : '规则由环境锁定 · 不可修改',
            height: 36 + (rules.length + 1) * 24 + 24,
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
