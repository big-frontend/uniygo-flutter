/// 练习页签：人机对决 / 残局挑战 / 新手引导 + 规则面板 + 残局选择层。
library;

import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/route.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/service_singleton.dart';
import 'package:duelink_ai_edo/duelink_puzzle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ygo_settings/theme/duel_sound.dart';
import '../../config/route.dart';
import '../../config/servers.dart';
import '../util/room_rules.dart';
import '../models/mode_models.dart';
import '../util/room_launch.dart';
import '../widgets/floating_cards.dart';
import '../widgets/mode_rail.dart';
import '../widgets/match_dial.dart';
import '../models/rule_rows.dart';
import '../widgets/room_rule_panel.dart';
import 'puzzle_panel.dart';

class TrainTab extends ConsumerStatefulWidget {
  const TrainTab({super.key});

  @override
  ConsumerState<TrainTab> createState() => _TrainTabState();
}

class _TrainTabState extends ConsumerState<TrainTab> {
  late final DuelModeTab _tab = DuelModes.tabs[2];

  int _selected = DuelModes.tabs[2].defaultIndex;
  RoomRuleConfig _config = const RoomRuleConfig();

  bool _puzzleOpen = false;
  Future<List<PuzzleInfo>>? _puzzleFuture;
  bool _busy = false;

  DuelModeEntry get _entry => _tab.entries[_selected];

  DuelEnvironment _environmentOf(YgoSettingsState settings) =>
      settings.aiServer233 &&
          settings.effectiveDuelServer == DuelServerPreference.koishi
      ? DuelEnvironment.koishi
      : DuelEnvironment.mercury233;

  DuelEnvironment _currentEnv() =>
      _environmentOf(ref.read(ygoSettingsProvider));

  @override
  void initState() {
    super.initState();
    final current = ModeSelection.instance.current;
    final index = _tab.entries.indexWhere((e) => identical(e, current));
    if (index >= 0) _selected = index;
    // 默认选「无禁限」。
    _config = _config.copyWith(banlist: communityNoBanlistIndex(_currentEnv()));
  }

  void _selectEntry(int index) {
    if (index == _selected) return;
    DuelSounds.tabSwitch();
    setState(() {
      _selected = index;
      _config = RoomRuleConfig(banlist: communityNoBanlistIndex(_currentEnv()));
    });
    ModeSelection.instance.select(_entry);
  }

  void _openPuzzlePicker() {
    DuelSounds.dialogOpen();
    setState(() {
      _puzzleOpen = true;
      _puzzleFuture ??= ServiceSingleton.instance.puzzleService.listPuzzles();
    });
  }

  Future<void> _run() async {
    if (_busy) return;
    _busy = true;
    try {
      switch (_entry.id) {
        case 'practice-ai':
          DuelSounds.pageTransition();
          // 与好友/自由房间一致：进入对局前记录当前模式与规则，
          // 首页匹配条才能在返回后显示刚决斗过的入口。
          ModeSelection.instance.rememberRoom(_entry, _config);
          await ModeSelection.instance.saved;
          if (!mounted) return;
          await startAiDuel(context, _config);
        case 'practice-puzzle':
          _openPuzzlePicker();
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(ygoSettingsProvider);
    final env = _environmentOf(settings);
    // 统一 banlist 后两服下标含义不同，环境变化时回到该服「无禁限」。
    ref.listen(
      ygoSettingsProvider.select((s) => (s.aiServer233, s.effectiveDuelServer)),
      (previous, next) {
        if (previous == null || previous == next) return;
        final nextEnv = next.$1 && next.$2 == DuelServerPreference.koishi
            ? DuelEnvironment.koishi
            : DuelEnvironment.mercury233;
        if (nextEnv == env) return;
        setState(() {
          _config = _config.copyWith(banlist: communityNoBanlistIndex(nextEnv));
        });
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
          title: switch (_entry.id) {
            'practice-ai' => '开始人机对战',
            'practice-puzzle' => '开始残局',
            _ => '敬请期待',
          },
          info: switch (_entry.id) {
            'practice-ai' =>
              settings.aiServer233
                  ? '${settings.effectiveDuelServer.label} · 在线人机'
                  : '本地人机 · 无需联网',
            'practice-puzzle' => '固定局面 · 一回合',
            _ => '教学关卡 · 开发中',
          },
          hint: switch (_entry.id) {
            'practice-ai' => '点击开始对战',
            'practice-puzzle' => '点击开始残局',
            _ => '暂未开放',
          },
          onTap: _run,
        ),
        RoomRulePanel(
          title: '规则设置',
          rows: [
            modeRow(_config, (v) => setState(() => _config = v)),
            ...baseRuleRows(_config, (v) => setState(() => _config = v)),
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
          checksTop: 236,
        ),
        if (_puzzleOpen)
          PuzzlePanel(
            future: _puzzleFuture,
            onSelect: (p) {
              setState(() => _puzzleOpen = false);
              startPuzzle(context, p);
            },
            onClose: () => setState(() => _puzzleOpen = false),
          ),
      ],
    );
  }
}

void startPuzzle(BuildContext context, PuzzleInfo info) {
  final script = info.scriptName;
  if (script.isEmpty) {
    return;
  }
  var puzzle = DuelEnvironment.puzzle;
  // 残局环境：URI 路径携带残局脚本（puzzle://local/<category>/<file>.lua），
  // 路径段逐个编码以兼容空格/方括号等特殊字符。
  final rel = script.startsWith('puzzle/') ? script.substring(7) : script;
  final encoded = rel.split('/').map(Uri.encodeComponent).join('/');
  Uri? uri = Uri.tryParse('${puzzle.schema}://${puzzle.host}/$encoded');
  final account = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(myCardAccountProvider);
  final username = account?.username.isNotEmpty == true
      ? account?.username
      : "Guest";
  router.go(
    Routes.duelRoom,
    extra: <String, Object?>{
      'uri': uri,
      'serverPassword': '',
      'username': username,
      'roomName': '残局',
    },
  );
}
