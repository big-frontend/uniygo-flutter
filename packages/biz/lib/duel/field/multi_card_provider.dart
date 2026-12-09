// 区域浏览器（墓地/除外/额外）派生 Provider：卡列表与选中卡菜单。
//
// 从 duel_field_derived.dart 拆出（multiCardEntries / multiCardActions /
// multiCardActivatableSequences 三个 provider 及实现）。动作解析的纯函数在
// action_resolve.dart，菜单 onTap 的共享回包逻辑在
// duel_action_menu_provider.dart（dispatchResolvedAction）。
//
// ⚠️ 手写 Provider 必须显式声明 `dependencies:`（列出所有 ref.watch/read 的
// 房间级 provider），否则会解析到根容器而不是房间 scope，详见
// duel_action_menu_provider.dart 文件头的维护约定。
//
// 订阅粒度说明：
// - multiCardEntries 要按 zoneKey 取整块区域码表（getZoneCodes），同时读
//   myController，无法只 select 单字段，保持整块 watch board。
// - multiCardActions / multiCardActivatableSequences 只用到 myController，
//   用 select 收窄。

import '../states/duel_menu.dart';
import '../../util/action_resolve.dart';
import 'duel_action_menu_provider.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'field_overlay_provider.dart';
import 'select_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ──────────────────────────────────────────
// 派生 Provider（手写 + 显式 dependencies）
// ──────────────────────────────────────────

/// 区域浏览器（墓地/除外/额外）内展示的卡列表。
final multiCardEntriesProvider =
    Provider.family<List<MultiCardEntry>, String>(
  (ref, zoneKey) => _multiCardEntries(ref, zoneKey),
  dependencies: [duelBoardProvider, selectProvider],
);

/// 区域浏览器内选中卡的操作菜单条目。
final multiCardActionsProvider =
    Provider.family<List<ActionMenuEntry>, String>(
  (ref, zoneKey) => _multiCardActions(ref, zoneKey),
  dependencies: [
    duelBoardProvider,
    selectProvider,
    fieldOverlayProvider,
    multiCardEntriesProvider,
  ],
);

/// 区域浏览器内「有可发动/可召唤动作」的卡位 sequence 集合
/// （墓地/除外/额外），驱动 tile 上的「可发动」标记。
///
/// 生效条件与可发动卡合并进列表的条件一致（idle 窗口 + 己方窗口），
/// sequence 口径与 [multiCardActionsProvider] 的匹配口径一致——
/// 被标记的 tile 点开后一定有可执行动作。
final multiCardActivatableSequencesProvider =
    Provider.family<Set<int>, String>(
  (ref, zoneKey) => _multiCardActivatableSequences(ref, zoneKey),
  dependencies: [duelBoardProvider, selectProvider],
);

// ──────────────────────────────────────────
// 实现
// ──────────────────────────────────────────

List<MultiCardEntry> _multiCardEntries(Ref ref, String zoneKey) {
  // myController 与 getZoneCodes(zoneKey) 都要用：前者判归属，后者取整块
  // 区域码表，无法只 select 单字段，保持整块 watch board。
  final board = ref.watch(duelBoardProvider);
  final select = ref.watch(selectProvider);

  final sequenceToCode = <int, int>{};
  final codes = board.getZoneCodes(zoneKey);
  for (var sequence = 0; sequence < codes.length; sequence++) {
    final code = codes[sequence];
    if (code > 0) {
      sequenceToCode[sequence] = code;
    }
  }

  final controller = controllerForZoneKey(zoneKey, board.myController);
  final location = locationForZoneKey(zoneKey);
  // 仅在当前确实持有 idle 响应窗口时，才把可发动卡合并进列表；
  // 否则 selectedIdleActions 是上一次窗口的残留，会注入已离开区域的幽灵卡。
  if (controller != null &&
      location != null &&
      select.hasIdleCommand &&
      select.hasActivePrompt) {
    for (final action in select.selectedIdleActions) {
      if (action.controller != controller ||
          action.location != location ||
          action.code <= 0) {
        continue;
      }
      sequenceToCode[action.locationSequence] = action.code;
    }
  }

  final sequences = sequenceToCode.keys.toList()..sort();
  return [
    for (final sequence in sequences)
      MultiCardEntry(sequence: sequence, code: sequenceToCode[sequence]!),
  ];
}

List<ActionMenuEntry> _multiCardActions(Ref ref, String zoneKey) {
  // 只订阅 myController：resolveZoneActions 除 myController 外不读 board
  // 其它字段（整块 watch 会让每次场地变动都重建菜单）。
  ref.watch(duelBoardProvider.select((s) => s.myController));
  final board = ref.read(duelBoardProvider);
  final select = ref.watch(selectProvider);
  final overlay = ref.watch(fieldOverlayProvider);
  final cardInfoN = ref.read(duelCardInfoProvider.notifier);
  final selectN = ref.read(selectProvider.notifier);
  final overlayN = ref.read(fieldOverlayProvider.notifier);

  final entries = ref.watch(multiCardEntriesProvider(zoneKey));
  final selectedSequence = overlay.selectedMultiCardSequence;
  if (selectedSequence == null) {
    return const [];
  }

  MultiCardEntry? selectedEntry;
  for (final entry in entries) {
    if (entry.sequence == selectedSequence) {
      selectedEntry = entry;
      break;
    }
  }
  final entry = selectedEntry;
  if (entry == null || entry.code <= 0) {
    return const [];
  }

  final location = locationForZoneKey(zoneKey);
  final controller = controllerForZoneKey(zoneKey, board.myController);
  if (location == null || controller == null) {
    return const [];
  }

  final cardInfo = cardInfoN.getCardInfo(entry.code);
  final actions = resolveZoneActions(
    controller,
    location,
    entry.code,
    selectedSequence,
    select,
    board,
  );
  final labels = disambiguateActionLabels(actions, cardInfo);
  return [
    for (var i = 0; i < actions.length; i++)
      ActionMenuEntry(
        label: labels[i],
        onTap: () => dispatchResolvedAction(
          actions[i],
          selectN: selectN,
          overlayN: overlayN,
          closeMultiCardInspector: true,
        ),
      ),
  ];
}

Set<int> _multiCardActivatableSequences(Ref ref, String zoneKey) {
  // 只用到 myController，按字段收窄订阅。
  final myController = ref.watch(
    duelBoardProvider.select((s) => s.myController),
  );
  final select = ref.watch(selectProvider);
  final controller = controllerForZoneKey(zoneKey, myController);
  final location = locationForZoneKey(zoneKey);
  if (controller == null ||
      location == null ||
      !select.hasIdleCommand ||
      !select.hasActivePrompt) {
    return const {};
  }
  return {
    for (final action in select.selectedIdleActions)
      if (action.controller == controller && action.location == location)
        action.locationSequence,
  };
}
