import 'package:duelink/duelink.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../states/duel_menu.dart';
import '../states/action_menu_state.dart';
import '../states/inspector_state.dart';
import '../../util/action_resolve.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'duel_log_provider.dart';
import 'select_provider.dart';

part 'inspector_provider.g.dart';

// 检视层：卡片详情检查器 + 多卡检查器（原区域浏览器）。
//
// 为什么合并：两者都是「只读查看面板」——打开不阻塞对局、不需要回包、
// 可以同时和操作菜单共存。原先它们分散在 inspector_provider（详情）
// 与 inspector_provider（多卡列表）两个文件里，页面要同时订阅两处状态才能
// 决定「点空白处该关谁」，属于同层职责被拆散。

/// 检视面板的 Notifier（卡片详情 + 多卡检查器）。
///
/// keepAlive: true 与其它房间级 provider 一致；按房间 ProviderScope
/// override 隔离。
///
/// 不声明 `dependencies`：本 provider 只做运行时 `ref.read`（让位时收掉
/// 战报层的提醒），与 DuelMessageRouter 同样的处理，避免把检视层绑死在
/// 生成器的依赖声明上。
@Riverpod(keepAlive: true)
class InspectorNotifier extends _$InspectorNotifier {
  @override
  InspectorState build() => const InspectorState();

  void applyStart(MsgStart msg) {
    clearLocalUi();
  }

  /// 打开/切换卡片检视。卡信息的异步加载由协调器负责。
  void applyInspect(
    int code,
    pkg.CardInfo? info, {
    bool preserveMultiCardInspector = false,
  }) {
    if (code <= 0) return;
    var next = state.copyWith(
      inspectedCardCode: code,
      inspectedCardInfo: info,
      showInspector: true,
    );
    if (!preserveMultiCardInspector) {
      next = next.copyWith(selectedMultiCardSequence: null);
    }
    state = next;
  }

  void dismissInspector() {
    if (!state.showInspector) return;
    state = state.copyWith(showInspector: false);
  }

  // ── 多卡检查器（原区域浏览器）──

  /// 打开多卡检查器（墓地/除外/额外卡组）。
  void openMultiCardInspector(String key) {
    state = state.copyWith(
      multiCardKey: key,
      selectedMultiCardSequence: null,
    );
  }

  /// 关闭多卡检查器；原本就未打开时返回 false
  /// （协调器据此决定是否播关闭音效）。
  bool closeMultiCardInspector() {
    if (state.multiCardKey == null) return false;
    state = state.copyWith(
      multiCardKey: null,
      selectedMultiCardSequence: null,
    );
    return true;
  }

  /// 检查器内点卡：选中并检视（保留检查器打开状态）。
  void applyMultiCardCardInspect(int sequence, int code, pkg.CardInfo? info) {
    var next = state.copyWith(selectedMultiCardSequence: sequence);
    if (code > 0) {
      next = next.copyWith(
        inspectedCardCode: code,
        inspectedCardInfo: info,
        showInspector: true,
      );
    }
    state = next;
  }

  /// 只清「卡片级选中」，检查器保持打开（动作执行后用）。
  void clearMultiCardSelection() {
    if (state.selectedMultiCardSequence == null) return;
    state = state.copyWith(selectedMultiCardSequence: null);
  }

  /// 更高优先级窗口出现时的统一让位：清空检视面板，并收掉顶部提醒。
  ///
  /// 提醒状态归战报层（[DuelLogNotifier.showNotice]），这里只负责让它
  /// 立即消失——否则提醒会压在刚打开的模态窗口上最多 2.4 秒。
  void clearLocalUi() {
    ref.read(duelLogProvider.notifier).dismissNotice();
    state = state.copyWith(
      showInspector: false,
      multiCardKey: null,
      selectedMultiCardSequence: null,
    );
  }
}

// ──────────────────────────────────────────
// 多卡检查器的派生数据
// ──────────────────────────────────────────

/// 多卡检查器内展示的卡列表。
final multiCardEntriesProvider =
    Provider.family<List<MultiCardEntry>, String>((ref, zoneKey) {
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
      // 只有当前确实持有 idle 响应窗口时才合并可发动卡：否则上一次窗口的
      // 残留会把已经离开区域的幽灵卡注入列表。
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
    }, dependencies: [duelBoardProvider, selectProvider]);

/// 多卡检查器内选中卡的操作条目。
final multiCardActionsProvider =
    Provider.family<List<ActionMenuEntry>, String>((ref, zoneKey) {
      ref.watch(duelBoardProvider.select((s) => s.myController));
      final board = ref.read(duelBoardProvider);
      final select = ref.watch(selectProvider);
      final inspector = ref.watch(inspectorProvider);
      final cardInfoN = ref.read(duelCardInfoProvider.notifier);

      final selectedSequence = inspector.selectedMultiCardSequence;
      if (selectedSequence == null) return const [];

      final entries = ref.watch(multiCardEntriesProvider(zoneKey));
      MultiCardEntry? selectedEntry;
      for (final entry in entries) {
        if (entry.sequence == selectedSequence) {
          selectedEntry = entry;
          break;
        }
      }
      final entry = selectedEntry;
      if (entry == null || entry.code <= 0) return const [];

      final location = locationForZoneKey(zoneKey);
      final controller = controllerForZoneKey(zoneKey, board.myController);
      if (location == null || controller == null) return const [];

      final cardInfo = cardInfoN.getCardInfo(entry.code);
      final actions = resolveZoneActions(
        controller,
        location,
        entry.code,
        selectedSequence,
        select,
        board,
      );
      final labels = [
        for (final action in actions) resolvedActionLabel(action, cardInfo),
      ];
      return [
        for (var i = 0; i < actions.length; i++)
          ActionMenuEntry(
            label: labels[i],
            onTap: () {
              // 检视面板的动作只需回包 + 清卡片级选中；菜单层与本文件
              // 无关（保持单向依赖，避免 provider 文件成环）。
              ref.read(selectProvider.notifier).respondCurrentCommand(
                actions[i].response,
              );
              ref.read(inspectorProvider.notifier).clearMultiCardSelection();
            },
          ),
      ];
    }, dependencies: [
      duelBoardProvider,
      selectProvider,
      inspectorProvider,
      multiCardEntriesProvider,
      duelCardInfoProvider,
    ]);

/// 多卡检查器内「有可发动动作」的卡位 sequence 集合。
final multiCardActivatableSequencesProvider =
    Provider.family<Set<int>, String>((ref, zoneKey) {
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
    }, dependencies: [duelBoardProvider, selectProvider]);
