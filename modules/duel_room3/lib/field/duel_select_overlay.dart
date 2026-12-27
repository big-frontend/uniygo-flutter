import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/states/random_event_state.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/states/select_state.dart';
import 'package:biz/widgets/hint_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'widgets/selector/card_grid_select_dialog.dart';
import 'widgets/selector/duel_rps_dialog.dart';
import 'widgets/selector/select_option_dialog.dart';
import 'widgets/selector/select_position_dialog.dart';
import 'widgets/selector/select_yes_no_dialog.dart';

import 'widgets/selector/announce_card_dialog.dart';
import 'widgets/selector/counter_allocator_dialog.dart';
import 'package:duel_room3/field/util/hud.dart';

import 'package:biz/duel/states/select/select_prompt.dart';
import 'package:biz/settings/ygo_settings_provider.dart';
import 'package:biz/util/idle_hint.dart';

/// 选择窗口 HUD（MDPro3 风格）：顶部提示横幅 + 就地选择操作栏 +
/// 模态对话框（是否/选项/表示形式/卡网格/指示物/排序/宣言卡名）。
///
/// 分发直接对 sealed 题面做穷尽 switch（新增变体会编译报错提醒补分支），
/// 各类弹窗各自独立文件；
/// 响应回包的 generation 在 build 时捕获并逐处传入，
/// 迟到响应由 biz 的 _acceptGeneration 门卫丢弃。
class DuelSelectOverlay extends ConsumerWidget {
  const DuelSelectOverlay({super.key, this.modalOnly = false});

  /// 实战的非模态操作由 FieldCommands 常驻展示，独立预览可继续单独挂载。
  final bool modalOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final select = ref.watch(selectProvider);
    final randomEventN = ref.watch(randomEventProvider.notifier);
    final selectN = ref.read(selectProvider.notifier);
    // 局内猜拳是独立必答窗口（不是 SelectPrompt），优先于普通选择窗。
    if (ref.watch(randomEventProvider.select((s) => s.event is RpsChallenge))) {
      return Stack(
        children: [
          Positioned.fill(
            child: PopScope(
              canPop: false,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.55),
                child: Center(
                  child: DuelRpsDialog(
                    onPick: randomEventN.respondRockPaperScissors,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final current = select.currentSelect;
    if (current == null) return const SizedBox.shrink();
    final mode = ref.watch(selectPromptModeProvider);
    if (modalOnly && mode != SelectPromptMode.modal) {
      return const SizedBox.shrink();
    }
    // 与场地页同一条 s：提示横幅是常驻浮层，尺寸/字号都按设计 canvas 收。
    final s = hudScaleOf(context);
    // 可放置处数：与 room1 的 place 提示同一来源（槽位 key 数量）。
    final placeCount = ref.watch(placeTargetFieldKeysProvider).length;
    // idle 窗口（主要阶段能做召唤/盖放/发动）没有模态题面，以前画面上一点
    // 提示都没有：玩家结算完一张卡后不知道「现在轮到我能做什么」，容易以为
    // 客户端卡住。这里常驻一条「现在能做什么」，与放置提示同一位置。
    final idleHint = mode == SelectPromptMode.none
        ? idleActionHint(select)
        : null;
    return Stack(
      children: [
        if (idleHint != null)
          Positioned(
            top: kHudTopRow * s,
            left: 0,
            right: 0,
            child: Center(
              child: HintBar(
                key: const ValueKey('idle-action-hint'),
                hint: idleHint,
              ),
            ),
          ),
        if (mode == SelectPromptMode.place)
          Positioned(
            top: kHudTopRow * s,
            left: 0,
            right: 0,
            child: Center(
              child: HintBar(
                key: const ValueKey('select-place-hint'),
                hint: placeCount == 1 ? '请选择放置区域' : '请选择放置区域（可选 $placeCount 处）',
              ),
            ),
          ),
        // 模态对话框（含遮罩与返回键拦截）
        if (mode == SelectPromptMode.modal)
          Positioned.fill(
            key: ValueKey(select.generation),
            // 作答槽位元数据（generation / hint / cancelable）从 state 取出后传参：
            // 题面本身只描述「这道题的内容」。
            child: _ModalScaffold(
              select: current,
              selectN: selectN,
              generation: select.generation,
              hint: select.hint,
              cancelable: select.cancelable,
            ),
          ),
        // 就地选择操作栏：取消（chain=「不连锁」）+ 确认/完成。
        //
        // 位置乘 s（贴着收窄后的手牌扇形上沿），但**栏内按钮不缩**：
        // 「确认」要能点中，0.42 倍后只剩 7dp 高。
        if (mode == SelectPromptMode.inline)
          Positioned(
            bottom: 155 * s,
            left: 0,
            right: 0,
            child: Center(child: _inlineActionBar(ref, select)),
          ),
      ],
    );
  }

  /// 就地选择操作栏：提示文案 + 取消 + 确认/完成。
  ///
  /// 显示条件与文案全部由题面变体派生（needsConfirmAction / needsFinishAction /
  /// cancelLabel），本层只负责摆位置；面板与 room1 共用 biz 的 HintBar。
  Widget _inlineActionBar(WidgetRef ref, SelectState state) {
    final prompt = state.currentSelect;
    if (prompt == null) return const SizedBox.shrink();
    final selectN = ref.read(selectProvider.notifier);
    final showFinish = prompt.needsFinishAction;
    final showConfirm = prompt.needsConfirmAction;
    final cancelLabel = prompt.cancelLabel(cancelable: state.cancelable);
    if (cancelLabel == null && !showFinish && !showConfirm) {
      return const SizedBox.shrink();
    }
    return HintBar(
      hint: state.selectHint,
      cancelLabel: cancelLabel,
      onCancel: selectN.cancelSelect,
      primaryLabel: showFinish
          ? '完成'
          : showConfirm
          ? '确认'
          : null,
      onPrimary: showFinish ? selectN.finishUnselect : selectN.confirmSelect,
      canPrimary: state.inlineSelectCanConfirm,
    );
  }
}

/// modal 弹窗脚手架：65% 黑遮罩阻断场地点击穿透；
/// PopScope 拦截返回键——可取消窗口的返回键 = 取消本次选择，
/// 不可取消时直接拦截（否则触发页面级「退出房间」）。
class _ModalScaffold extends StatelessWidget {
  const _ModalScaffold({
    required this.select,
    required this.selectN,
    required this.generation,
    required this.hint,
    required this.cancelable,
  });

  final SelectPrompt select;
  final SelectNotifier selectN;

  /// 作答槽位序号（SelectState.generation），回包时原样带回。
  final int generation;

  /// 引擎下发的选择提示（SelectState.hint）。
  final String? hint;

  /// 作答槽位是否可取消（SelectState.cancelable）。
  final bool cancelable;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (cancelable) selectN.cancelSelect();
      },
      child: Container(
        color: Colors.black.withValues(alpha: 0.65),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(
              MediaQuery.viewInsetsOf(context).bottom > 0 ? 2 : 16,
            ),
            child: _ModalForSelect(
              select: select,
              generation: generation,
              hint: hint,
              cancelable: cancelable,
            ),
          ),
        ),
      ),
    );
  }
}

/// 按窗口类型分发 modal 弹窗；所有 respond* 调用都携带 build 时捕获的
/// generation（biz _acceptGeneration 依赖它丢弃迟到响应）。
class _ModalForSelect extends ConsumerWidget {
  const _ModalForSelect({
    required this.select,
    required this.generation,
    required this.hint,
    required this.cancelable,
  });

  final SelectPrompt select;

  /// 作答槽位序号（SelectState.generation），回包时原样带回。
  final int generation;

  /// 引擎下发的选择提示（SelectState.hint）。
  final String? hint;

  /// 作答槽位是否可取消（SelectState.cancelable）。
  final bool cancelable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(selectProvider.notifier);
    final chainMultiSelect = ref.watch(
      ygoSettingsProvider.select((s) => s.chainMultiSelect),
    );
    switch (select) {
      case YesNoPrompt():
      case EffectYnPrompt():
        final isEffect = select is EffectYnPrompt;
        // 是/否按钮恒显：cancelable 是「可取消窗口」语义（控制返回键），
        // 不是「可拒绝」；否则玩家无法拒绝发动效果（对局级错误）。
        return DuelYesNoDialog(
          title: hint ?? (isEffect ? '是否发动效果？' : '是否执行？'),
          onYes: () => isEffect
              ? notifier.respondSelectEffectYn(true, generation: generation)
              : notifier.respondSelectYesNo(true, generation: generation),
          onNo: () => isEffect
              ? notifier.respondSelectEffectYn(false, generation: generation)
              : notifier.respondSelectYesNo(false, generation: generation),
        );
      case OptionPrompt():
      case AnnounceNumberPrompt():
      case AnnounceAttribPrompt():
      case AnnounceRacePrompt():
        // 回哪种响应由题面变体决定：选项/宣言数值/属性/种族各有对应编码。
        void onPick(int index) {
          switch (select) {
            case AnnounceNumberPrompt():
              notifier.respondAnnounceNumber(index, generation: generation);
            case AnnounceAttribPrompt():
              notifier.respondAnnounceAttrib(index, generation: generation);
            case AnnounceRacePrompt():
              notifier.respondAnnounceRace(index, generation: generation);
            default:
              notifier.respondSelectOption(index, generation: generation);
          }
        }

        return DuelOptionDialog(select: select, hint: hint, onPick: onPick);
      case PositionPrompt():
        return DuelPositionDialog(
          select: select,
          onPick: (position) =>
              notifier.respondSelectPosition(position, generation: generation),
        );
      case AnnounceCardPrompt():
        final declarable = ref.watch(
          selectProvider.select((s) => s.announceCardDeclarableCodes),
        );
        return AnnounceCardDialog(
          hint: hint,
          declarableCodes: declarable,
          onLoadDeclarable: notifier.loadDeclarableCards,
          onSearch: notifier.searchAnnounceCards,
          onSelect: (code) =>
              notifier.respondAnnounceCard(code, generation: generation),
        );
      case CardPrompt():
      case TributePrompt():
      case ChainPrompt():
      case UnselectPrompt():
      case SumPrompt():
        return _cardGridFor(
          select,
          notifier,
          generation,
          hint,
          cancelable,
          chainMultiSelect,
        );
      case CounterPrompt():
        final cardInfoN = ref.read(duelCardInfoProvider.notifier);
        return CounterAllocatorDialog(
          select: select,
          hint: hint,
          cardNameBuilder: (code) =>
              cardInfoN.getCardInfo(code)?.name ?? 'Card #$code',
          onSubmit: (counts) =>
              notifier.respondSelectCounter(counts, generation: generation),
          onCancel: cancelable
              ? () => notifier.respondSelectCounter(
                  const [],
                  generation: generation,
                )
              : null,
        );
      case SortPrompt():
        return CardGridSelectDialog(
          select: select,
          title: hint ?? '按顺序点击卡片进行排序',
          ordered: true,
          submitLabel: '确认排序',
          onSubmit: (indices) =>
              notifier.respondSortCard(indices, generation: generation),
        );
      case IdleCmdPrompt():
      case BattleCmdPrompt():
      case PlacePrompt():
        return const SizedBox.shrink();
    }
  }

  /// card/tribute/chain/unselect/sum 的 modal 卡网格回包分发。
  Widget _cardGridFor(
    SelectPrompt select,
    SelectNotifier notifier,
    int generation,
    String? hint,
    bool cancelable,
    bool chainMultiSelect,
  ) {
    final title = hint ?? '请选择卡片';
    switch (select) {
      case ChainPrompt():
        if (select.options.length > 1 && chainMultiSelect) {
          return CardGridSelectDialog(
            key: ValueKey(generation),
            select: select,
            title: '按发动顺序选择连锁，可多选',
            ordered: true,
            submitLabel: '确认发动',
            onSubmit: (indices) =>
                notifier.respondChainOrder(indices, generation: generation),
            onCancel: cancelable
                ? () => notifier.respondSelectChain(-1, generation: generation)
                : null,
            cancelLabel: '不连锁',
          );
        }
        return CardGridSelectDialog(
          select: select,
          title: select.options.length > 1 ? '选择要发动的连锁' : title,
          onImmediateTap: (i) =>
              notifier.respondSelectChain(i, generation: generation),
          onCancel: cancelable
              ? () => notifier.respondSelectChain(-1, generation: generation)
              : null,
          cancelLabel: '不连锁',
        );
      case UnselectPrompt():
        // 点卡即回 toggle；「完成」回 -1 确认当前勾选。
        return CardGridSelectDialog(
          select: select,
          title: title,
          onImmediateTap: (i) =>
              notifier.respondSelectUnselectCard(i, generation: generation),
          submitLabel: '完成',
          onSubmit: (_) =>
              notifier.respondSelectUnselectCard(null, generation: generation),
          onCancel: cancelable
              ? () => notifier.respondSelectUnselectCard(
                  null,
                  generation: generation,
                )
              : null,
        );
      case SumPrompt():
        return CardGridSelectDialog(
          select: select,
          title: title,
          canSubmit: notifier.isSumSelectionValid,
          onSubmit: (indices) =>
              notifier.respondSelectSum(indices, generation: generation),
          onCancel: cancelable
              ? () =>
                    notifier.respondSelectSum(const [], generation: generation)
              : null,
        );
      default:
        // card / tribute：单选（min==max==1）点卡即答，多选确认提交。
        // 单选 ⇔ 不需要确认按钮（题面按数量约束自己判定）。
        final single = !select.needsConfirmAction;
        return CardGridSelectDialog(
          select: select,
          title: title,
          onImmediateTap: single
              ? (i) => notifier.respondSelectCard([i], generation: generation)
              : null,
          onSubmit: (indices) =>
              notifier.respondSelectCard(indices, generation: generation),
          onCancel: cancelable
              ? () =>
                    notifier.respondSelectCard(const [], generation: generation)
              : null,
        );
    }
  }
}
