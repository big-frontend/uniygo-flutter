import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'widgets/overlay/announce_card_dialog.dart';
import 'widgets/overlay/announce_choice_dialog.dart';
import 'widgets/overlay/card_selector.dart';
import 'widgets/overlay/counter_allocator_dialog.dart';
import 'widgets/overlay/position_selector.dart';
import 'widgets/overlay/select_prompt_layer.dart';
import 'widgets/overlay/yes_no_dialog.dart';
import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/duel/states/select_state.dart';

/// 选择提示层：把 select 子状态组装成 [SelectPromptLayer] 的纯 UI props。
///
/// 选择响应（respondXxx）的分发全部收口在这里；所有 respond* 调用都在
/// build 时捕获当前窗口的 generation，过期窗口（generation 不匹配）的
/// 响应由 notifier 丢弃。检视卡片（onInspectCard）由页面注入。
class DuelSelectOverlay extends ConsumerWidget {
  const DuelSelectOverlay({
    super.key,
    required this.mode,
    required this.onInspectCard,
  });

  final SelectPromptMode mode;
  final void Function(int code) onInspectCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(selectProvider);
    final select = state.currentSelect;
    final selectN = ref.read(selectProvider.notifier);
    // 本层只用到场地事实里的我方控制者编号（订阅 board 子 provider 即可），
    // 卡名回查走 cardInfo 子 notifier。
    final cardInfoN = ref.read(duelCardInfoProvider.notifier);
    final myController = ref.watch(
      duelBoardProvider.select((b) => b.myController),
    );

    switch (mode) {
      case SelectPromptMode.none:
        return const SizedBox.shrink();
      case SelectPromptMode.place:
        return SelectPromptLayer(
          mode: mode,
          placeTargetCount: state.placeTargetFieldKeys.length,
        );
      case SelectPromptMode.inline:
        // 显示条件来自题面变体自身：多选才要确认、解除选择才要完成；
        // 取消文案由 cancelLabel 按题面语义给出（连锁是「不连锁」）。
        return SelectPromptLayer(
          mode: mode,
          inlineHint: state.selectHint,
          inlineCancelLabel:
              select?.cancelLabel(cancelable: state.cancelable),
          inlineShowFinish: select?.needsFinishAction ?? false,
          inlineShowConfirm: select?.needsConfirmAction ?? false,
          inlineCanConfirm: state.inlineSelectCanConfirm,
          onInlineCancel: selectN.cancelSelect,
          onInlineFinish: selectN.finishUnselect,
          onInlineConfirm: selectN.confirmSelect,
        );
      case SelectPromptMode.modal:
        return SelectPromptLayer(
          mode: mode,
          modalChild: select == null
              ? null
              : _buildSelectModal(
                  selectN,
                  cardInfoN,
                  select,
                  state.announceCardDeclarableCodes,
                  myController,
                  generation: state.generation,
                  hint: state.hint,
                  cancelable: state.cancelable,
                ),
          modalCancelable: state.cancelable,
          onModalCancel: selectN.cancelSelect,
        );
    }
  }

  Widget _buildSelectModal(
    SelectNotifier selectN,
    DuelCardInfoNotifier cardInfoN,
    SelectPrompt select,
    Set<int>? declarableCodes,
    int myController, {
    required int generation,
    required String? hint,
    required bool cancelable,
  }) {
    // 直接对窗口变体做模式匹配：只有对应变体才携带所需字段（如 effectYn /
    // yesNo 的卡图来源、announce* 的候选表），sealed 体系下编译器可穷尽校验。
    switch (select) {
      case CardPrompt():
      case TributePrompt():
        return CardSelector(
          select: select,
          onSelect: (sequences) =>
              selectN.respondSelectCard(sequences, generation: generation),
          onCancel: () => selectN.respondSelectCard([], generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      case UnselectPrompt():
        return CardSelector(
          select: select,
          onSelect: (sequences) => selectN.respondSelectUnselectCard(
            sequences.isEmpty ? null : sequences.first,
            generation: generation,
          ),
          onCancel: () =>
              selectN.respondSelectUnselectCard(null, generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      case ChainPrompt():
        return CardSelector(
          select: select,
          onSelect: (sequences) => selectN.respondSelectChain(
            sequences.isNotEmpty ? sequences.first : -1,
            generation: generation,
          ),
          onCancel: () =>
              selectN.respondSelectChain(-1, generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      case PositionPrompt():
        return PositionSelector(
          select: select,
          onSelect: (position) =>
              selectN.respondSelectPosition(position, generation: generation),
        );
      case EffectYnPrompt(:final options):
        return YesNoDialog(
          message: '是否发动效果？',
          cardCode: options.isNotEmpty ? options.first.code : null,
          onInspectCard: onInspectCard,
          onYes: () =>
              selectN.respondSelectEffectYn(true, generation: generation),
          onNo: () =>
              selectN.respondSelectEffectYn(false, generation: generation),
        );
      case YesNoPrompt():
        return YesNoDialog(
          message: '是否执行？',
          // 一般的是/否确认不携带被问询的卡（引擎不下发），无卡图。
          cardCode: null,
          onInspectCard: onInspectCard,
          onYes: () => selectN.respondSelectYesNo(true, generation: generation),
          onNo: () => selectN.respondSelectYesNo(false, generation: generation),
        );
      case OptionPrompt():
        return CardSelector(
          select: select,
          onSelect: (sequences) => selectN.respondSelectOption(
            sequences.isNotEmpty ? sequences.first : 0,
            generation: generation,
          ),
          onCancel: () =>
              selectN.respondSelectOption(0, generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      case AnnounceCardPrompt():
        return AnnounceCardDialog(
          declarableCodes: declarableCodes,
          onLoadDeclarable: selectN.loadDeclarableCards,
          onSearch: selectN.searchAnnounceCards,
          onSelect: (code) =>
              selectN.respondAnnounceCard(code, generation: generation),
          onInspectCard: onInspectCard,
        );
      case AnnounceNumberPrompt(:final options):
        return AnnounceChoiceDialog(
          title: '宣言数值',
          options: options,
          onSelect: (index) =>
              selectN.respondAnnounceNumber(index, generation: generation),
        );
      case AnnounceAttribPrompt(:final options):
        return AnnounceChoiceDialog(
          title: '宣言属性',
          options: options,
          onSelect: (index) =>
              selectN.respondAnnounceAttrib(index, generation: generation),
        );
      case AnnounceRacePrompt(:final options):
        return AnnounceChoiceDialog(
          title: '宣言种族',
          options: options,
          onSelect: (index) =>
              selectN.respondAnnounceRace(index, generation: generation),
        );
      case SumPrompt():
        return CardSelector(
          select: select,
          isSumSelectionValid: selectN.isSumSelectionValid,
          onSelect: (sequences) =>
              selectN.respondSelectSum(sequences, generation: generation),
          onCancel: () => selectN.respondSelectSum([], generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      case CounterPrompt():
        return CounterAllocatorDialog(
          select: select,
          cardNameBuilder: (code) =>
              cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
          onInspectCard: onInspectCard,
          onSubmit: (counts) =>
              selectN.respondSelectCounter(counts, generation: generation),
          // 可取消性读作答槽位，不是题面字段。
          onCancel: cancelable
              ? () => selectN.respondSelectCounter(
                  const [],
                  generation: generation,
                )
              : null,
        );
      case SortPrompt():
        return CardSelector(
          select: select,
          onSelect: (sequences) =>
              selectN.respondSortCard(sequences, generation: generation),
          onCancel: () => selectN.respondSortCard([], generation: generation),
          onInspectCard: onInspectCard,
          myController: myController,
          hint: hint,
          cancelable: cancelable,
        );
      // 空闲/战斗指令与放置题面不弹模态框（由阶段菜单与场地槽位承载）。
      case IdleCmdPrompt():
      case BattleCmdPrompt():
      case PlacePrompt():
        return const SizedBox.shrink();
    }
  }
}
