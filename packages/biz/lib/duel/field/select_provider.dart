import '../room/duel_room_provider.dart';
import 'dart:async';
import 'package:applog/console.dart' as console;

import 'package:biz/card_image_loader.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:duelink/duelink.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:resource_data/card_info.dart';
import 'package:resource_strings_mycard/ygo_strings_mycard.dart';

import '../states/duel_board_state.dart';
import 'duel_board_provider.dart';
import 'duel_chain_provider.dart';
import '../states/chain_response_mode.dart';
import '../states/duel_field_helpers.dart';
import '../../util/action_resolve.dart';
import '../../util/field_zone_key.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../states/select/select_prompt.dart';
import '../states/select_state.dart';

part 'select_provider.g.dart';

/// 已回包题面的快照：题面 + 作答槽位元数据。
///
/// 三者同为「一次作答」的最小重放信息，MSG_RETRY 重开时缺一不可
/// （只留题面会丢掉引擎提示与可取消性）。
typedef _RespondedPrompt = ({
  SelectPrompt prompt,
  String? hint,
  bool cancelable,
});

/// 选择题面的 Notifier：持有全部 MSG_SELECT_* / MSG_SORT_CARD /
/// MSG_ANNOUNCE_CARD 的消息应用逻辑，以及 respond* 回包编码。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
///
/// 局内猜拳（MSG_ROCK_PAPER_SCISSORS）不在本类：出题/出拳/展示都在
/// RandomEventNotifier，出拳即收题面，也不参与本类的 MSG_RETRY 重开。
@Riverpod(keepAlive: true)
class SelectNotifier extends _$SelectNotifier {
  late YgoDataService _dataService;
  IDuelService? _duelService;

  /// 作答槽位序号计数器：只增不减（reset 也不归零），
  /// 保证跨题面、跨对局的陈旧 UI 响应都能被识别并丢弃。
  int _generationCounter = 0;

  /// 最近一次 MSG_ANNOUNCE_CARD 的原始消息：MSG_RETRY 时据此重开题面。
  MsgAnnounceCard? _lastAnnounceCard;

  /// 最近一次已回包的题面快照（题面 + 作答槽位元数据）；
  /// MSG_RETRY 表示服务端要求重答时用它重开。
  _RespondedPrompt? _lastRespondedPrompt;

  /// 最近一次 MSG_HINT selectMessage 的选择提示文案，待下一个选择题面消费。
  String? _pendingSelectHint;

  /// 最近一次 MSG_HINT selectMessage 解析出的待放置卡码（如连接召唤前
  /// 服务端下发的被召唤卡码），待下一个选择题面消费；用于自动选位时
  /// 识别连接怪兽并优先放入额外怪兽区。
  int? _pendingPlaceCardCode;

  /// 我方引擎玩家编号：MSG_START 时按 isPlayer0 登记，之后本层自己判断题面归属。
  ///
  /// 默认 0 与 board 的默认座位一致（单测/回放可能不喂 MSG_START）；真实对局
  /// 一定先收到 MSG_START，随后以服务端下发的座位为准。
  int myController = 0;

  @override
  SelectState build() {
    _dataService = ref.watch(dataServiceProvider);
    _duelService = ref.watch(duelServiceProvider);
    // 连锁响应模式以全局设置为唯一来源：设置弹窗与对局工具栏改的同一份值。
    ref.listen(
      ygoSettingsProvider.select((s) => s.chainResponseMode),
      (_, next) => _applyChainResponseMode(next),
    );
    // 关闭连锁多选时清掉尚未消费的预选队列，避免之前排队的连锁仍被自动续答。
    ref.listen(ygoSettingsProvider.select((s) => s.chainMultiSelect), (
      _,
      next,
    ) {
      if (!next) clearChainOrder();
    });
    return SelectState(
      chainResponseMode: ref.read(ygoSettingsProvider).chainResponseMode,
    );
  }

  void _applyChainResponseMode(ChainResponseMode mode) {
    if (state.chainResponseMode == mode) return;
    state = state.copyWith(chainResponseMode: mode);
  }

  void applyStart(MsgStart msg) {
    // 新对局开始（首局或 Match 局间）：先清空上一局的作答/展示/浮层，
    // 避免 Match 局间状态串台，再由 handleStart 写入新局初始事实。
    resetForNewDuel();
    // 注意别写成「myController: ...」（那是标签语句，什么都不赋值）。
    myController = msg.isPlayer0 ? 0 : 1;
  }

  /// 跨 provider 的只读访问器：方法体内不再散落 `ref.read(…)`。
  /// 全部用 `ref.read`（不登记依赖），随用随取。
  /// - [_settings]：全局设置（自动选位开关）。
  /// - [_strings]：引擎字符串表（MSG_SELECT_OPTION 的系统文案）。
  YgoSettingsState get _settings => ref.read(ygoSettingsProvider);
  StringsService get _strings => ref.read(stringsServiceProvider);

  // ──────────────────────────────────────────
  // 选择响应
  // ──────────────────────────────────────────

  /// 缓存引擎下发的选择提示文案（MSG_HINT selectMessage），
  /// 供紧随其后的 MSG_SELECT_* 题面消费。
  void setSelectHint(String? hint) {
    _pendingSelectHint = (hint == null || hint.isEmpty) ? null : hint;
  }

  /// 缓存引擎下发的待放置卡码（MSG_HINT selectMessage 的 hintData 解析为
  /// 卡码时），供紧随其后的 MSG_SELECT_PLACE 自动选位判断卡种（连接怪兽
  /// 优先额外怪兽区）；非卡码提示传 null 以清掉残留。
  void setPendingPlaceCardCode(int? code) {
    _pendingPlaceCardCode = code;
  }

  /// 进入一次作答：写入题面与作答槽位元数据（hint / generation / cancelable），
  /// 预热卡图缓存。
  ///
  /// 题面（SelectPrompt）只描述「这道题的内容」，「当前这个作答槽位」的
  /// 三项元数据写在 [SelectState] 上——两者在同一次 state 写入里落地，
  /// generation 语义因此统一（每次进入作答自增一次）。
  /// （unselect 题面的初始勾选由 applySelectUnselectCard 在进入作答后补写。）
  ///
  /// [player] 是消息自带的题面所有者（msg.player）；题面本身不持有
  /// 该字段（能落到 state 的题面恒为本机玩家的，见 apply* 的过滤）。
  /// 提示文案只来自「待消费的 MSG_HINT」（[setSelectHint] 缓存的那条）：
  /// 重开题面时由 [handleRetry] 先把原提示写回该缓存，语义与首开一致。
  ///
  /// 进入作答前先过 [_tryAutoAnswer]：若该题面是「恰好一个必选项且不可
  /// 取消」的无脑选择，直接代为应答、不弹 UI，减少无意义点击。
  /// 题面归属由调用方（router）判定：对手题面根本不会调进来，
  /// 本层不再持有 myController、也不做「是不是本机」的分支。
  void _openPrompt(SelectPrompt prompt, {bool cancelable = false}) {
    // 新题面出现 = 上一条应答已被接受，清掉重试缓存。
    _lastRespondedPrompt = null;
    final slotHint = _pendingSelectHint;
    _pendingSelectHint = null;
    // 待放置卡码与提示文案同为「下一个题面消费」语义；非放置题面消费不到，
    // 在此统一清掉，避免陈旧卡码污染后续（可能跨回合的）放置题面。
    _pendingPlaceCardCode = null;
    if (_tryAutoAnswer(prompt, cancelable)) {
      // 已自动应答：清掉可能残留的题面，不占用 generation。
      state = state.copyWith(
        currentSelect: null,
        hint: null,
        cancelable: false,
        selectedOptionIndices: const {},
      );
      return;
    }
    state = state.copyWith(
      currentSelect: prompt,
      hint: slotHint,
      generation: ++_generationCounter,
      cancelable: cancelable,
      selectedOptionIndices: const {},
    );
    _preloadSelectImages(prompt);
  }

  /// 单一必选项自动应答：命中 [isForcedSingleSelect] 时直接代为选择
  /// （下标 0）并返回 true；否则返回 false 走正常流程。
  ///
  /// [cancelable] 是本次作答槽位的可取消性（尚未写入 state，故由调用方传入）。
  bool _tryAutoAnswer(SelectPrompt prompt, bool cancelable) {
    if (prompt.options.any((o) => o.overlaySequence != null)) return false;
    if (_duelService == null) return false;
    if (!isForcedSingleSelect(prompt, cancelable: cancelable)) return false;
    // isForcedSingleSelect 只放行 card / tribute 且恰有一个必选项。
    final only = switch (prompt) {
      CardPrompt(:final options) when options.length == 1 => options.single,
      TributePrompt(:final options) when options.length == 1 => options.single,
      _ => null,
    };
    if (only != null) {
      // isForcedSingleSelect 只放行 card / tribute，日志按变体名区分。
      final kind = prompt is CardPrompt ? 'card' : 'tribute';
      console.log(
        '_tryAutoAnswer: auto-select single forced $kind '
        '(code=${only.code} c=${only.controller} z=${only.zone} s=${only.sequence})',
      );
    }
    _sendResponse(CtosGameMsgResponse.selectMulti([0]));
    return true;
  }

  /// 记录当前等待玩家处理的题面，同时预热所有选项的卡图缓存。
  ///
  /// [player] 为题面所有者（msg.player），非本机玩家的题面会被丢弃。
  /// [cancelable] 为该作答槽位是否可取消（引擎 cancelable 语义）。
  /// 归属判断由调用方负责：本层不接收 player，也不丢弃「对手题面」。
  void setSelect(SelectPrompt prompt, {bool cancelable = false}) {
    _openPrompt(prompt, cancelable: cancelable);
  }

  /// 预热 CardSelector 中所有卡片图片到 [CardImageLoader] 全局缓存。
  /// 选卡弹窗卡片约 92px 宽，按 256 目标宽度降采样解码，避免全尺寸
  /// 400px 图占内存。
  void _preloadSelectImages(SelectPrompt select) {
    // SumPrompt 的必选段同样会展示，需一并预热卡图；其余变体统一按
    // [optionsOf] 的候选项预热（无候选项的变体解析为空表，不加载）。
    final mustOptions = select is SumPrompt
        ? select.mustOptions
        : const <SelectOption>[];
    final codes = [
      for (final option in [...mustOptions, ...optionsOf(select)]) option.code,
    ];
    for (final code in codes) {
      if (code <= 0) continue;
      // 预热也走退避重试：瞬时失败不留下「选卡弹窗永远占位图」；
      // 返回的是调用方自持克隆，用完必须 dispose。
      unawaited(
        CardImageLoader.I
            .loadWithRetry(code, targetWidth: CardImageLoader.fieldDecodeWidth)
            .then((image) => image?.dispose()),
      );
    }
  }

  /// 清除当前选择请求（题面与作答槽位元数据一起清掉）。
  void _clearSelect() {
    state = state.copyWith(
      currentSelect: null,
      hint: null,
      cancelable: false,
      selectedOptionIndices: const {},
      announceCardDeclarableCodes: null,
    );
  }

  /// 新对局（MSG_START）重置：清题面与重试缓存，避免上一局的题面复活。
  void resetForNewDuel() {
    clearChainOrder();
    _lastRespondedPrompt = null;
    _lastAnnounceCard = null;
    _clearSelect();
  }

  /// 处理服务端 MSG_RETRY：重开刚刚被拒绝的题面，让玩家重选。
  ///
  /// 优先使用 `_lastRespondedPrompt`（任意题面）；宣言卡名题面另留
  /// `_lastAnnounceCard` 兜底。不重开的话，客户端已 clearSelect，
  /// 服务端仍在等待重答，对局会卡死。
  void handleRetry() {
    _chainOrder.clear();
    if (state.currentSelect != null) return;
    // 优先重开刚刚被拒的通用题面；宣言卡名题面保留原有兜底路径。
    // 作答槽位元数据（hint / cancelable）随快照一起恢复，重开后的题面
    // 与原题面等价。
    final last = _lastRespondedPrompt;
    if (last != null) {
      _lastRespondedPrompt = null;
      // 重开的题面要恢复原提示：写回「下一个题面消费」的缓存，
      // 与首次下发时 MSG_HINT → 题面的路径完全一致。
      _pendingSelectHint = last.hint;
      _openPrompt(last.prompt, cancelable: last.cancelable);
      return;
    }
    final announce = _lastAnnounceCard;
    if (announce != null) {
      applyAnnounceCard(announce);
    }
  }

  void _sendResponse(CtosGameMsgResponse response) {
    // 回包前留一份题面快照：服务端回 MSG_RETRY 时重新打开相同题面，
    // 而不是让对局停在「无题可答」。
    final prompt = state.currentSelect;
    _lastRespondedPrompt = prompt == null
        ? null
        : (prompt: prompt, hint: state.hint, cancelable: state.cancelable);
    _duelService?.playGameResponse(response);
  }

  /// generation 门卫：UI 回传的 generation 与当前作答槽位不一致时，
  /// 说明是陈旧 UI 的迟到点击，记录日志并忽略。
  /// generation 为 null（旧调用方未传）时不做门卫。
  ///
  /// 没有待作答的题面时（已 clearSelect）任何 generation 都视为陈旧，
  /// 与「题面自带 generation 时 currentSelect?.generation 为 null」等价。
  bool _acceptGeneration(int? generation, String method) {
    if (generation == null) return true;
    final current = state.currentSelect == null ? null : state.generation;
    if (generation != current) {
      console.log(
        '$method: stale generation $generation (current prompt generation=$current), ignored',
      );
      return false;
    }
    return true;
  }

  /// respond* 公共模板：generation 门卫 → 回包 → 清场。
  ///
  /// [method] 只作为陈旧 generation 的日志前缀，取值与调用方 respond* 的
  /// 方法名一致（日志文案因此与模板化前逐字相同）。
  void _respond(
    String method,
    CtosGameMsgResponse response, {
    int? generation,
  }) {
    if (!_acceptGeneration(generation, method)) return;
    _sendResponse(response);
    _clearSelect();
  }

  void respondIdleCmd(int sequence, {int? generation}) => _respond(
    'respondIdleCmd',
    CtosGameMsgResponse.selectIdleCmd(sequence),
    generation: generation,
  );

  /// 计时耗尽前的兜底「推进题面」。
  ///
  /// 只在指令题面（主要阶段 / 战斗阶段）且**没有任何卡片动作**时生效：
  /// 玩家此时唯一能点的就是阶段按钮，卡着不动只会被服务器按超时断开
  /// （房间整个丢失）。有可发动/可攻击的卡一律不动——那是在思考。
  ///
  /// - 主要阶段：能结束回合就结束回合，否则进战斗阶段；
  /// - 战斗阶段：先进主要阶段 2（保留盖卡/发动机会），不允许时再结束回合。
  ///
  /// 返回是否真的代为应答。
  bool autoPassIfStalled(StocTimeLimit limit) {
    /// 计时只剩个位数时兜底推进题面。
    ///
    /// 服务器对「不响应」的处置是直接断开 socket（房间连同对局一起没了），
    /// 比误判一次「结束阶段」代价大得多。只在指令题面且无任何卡片动作时
    /// 生效（见 [SelectNotifier.autoPassIfStalled]），玩家在思考时不动。
    if (limit.player != myController) return false;
    if (limit.leftTime > 8) return false;
    final prompt = state.currentSelect;
    if (prompt is IdleCmdPrompt) {
      if (state.selectedIdleActions.isNotEmpty) return false;
      if (!state.enableEp && !state.enableBp) return false;
      respondIdleCmd(state.enableEp ? 7 : 6);
      return true;
    }
    if (prompt is BattleCmdPrompt) {
      if (state.selectedBattleActions.isNotEmpty) return false;
      if (!state.enableM2 && !state.enableEp) return false;
      respondBattleCmd(state.enableM2 ? 2 : 3);
      return true;
    }
    return false;
  }

  void respondBattleCmd(int sequence, {int? generation}) => _respond(
    'respondBattleCmd',
    CtosGameMsgResponse.selectBattleCmd(sequence),
    generation: generation,
  );

  bool respondCurrentCommand(int sequence, {int? generation}) {
    if (state.hasIdleCommand) {
      respondIdleCmd(sequence, generation: generation);
      return true;
    }
    if (state.hasBattleCommand) {
      respondBattleCmd(sequence, generation: generation);
      return true;
    }
    return false;
  }

  void respondSelectCard(List<int> sequences, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondSelectCard')) return;
    final select = state.currentSelect;
    // 只有 card / tribute 变体带「按位置选卡」的候选项；其余变体为 null，
    // 表示不打印选项明细（与 optionsOf 的空表语义不同）。
    final cardOptions = select is CardPrompt || select is TributePrompt
        ? optionsOf(select)
        : null;
    if (cardOptions != null) {
      final summary = sequences
          .map((index) {
            if (index < 0 || index >= cardOptions.length) {
              return '#$index';
            }
            final option = cardOptions[index];
            return '#$index code=${option.code} c=${option.controller} z=${option.zone} s=${option.sequence}';
          })
          .join(', ');
      console.log('respondSelectCard: [$summary]');
    }
    _sendResponse(CtosGameMsgResponse.selectMulti(sequences));
    _clearSelect();
  }

  // SELECT_CHAIN 每题只接收一个下标。下一题可能重排，按位置、卡号和
  // 效果描述重新匹配；候选缺失或有歧义时交回手动选择。
  List<MsgSelectChainOption> _chainWindow = const [];
  final _chainOrder = <MsgSelectChainOption>[];

  void clearChainOrder() {
    _chainWindow = const [];
    _chainOrder.clear();
  }

  void respondChainOrder(List<int> indices, {required int generation}) {
    if (!_acceptGeneration(generation, 'respondChainOrder')) return;
    final prompt = state.currentSelect;
    if (prompt is! ChainPrompt ||
        indices.isEmpty ||
        indices.toSet().length != indices.length ||
        indices.any((i) => i < 0 || i >= prompt.options.length)) {
      return;
    }
    _chainOrder.clear();
    // 未开启连锁多选时只允许单发：即使调用方带了多个下标，也只提交第一个，
    // 不建立后续自动续答队列。
    if (_settings.chainMultiSelect &&
        _chainWindow.length == prompt.options.length) {
      _chainOrder.addAll(indices.skip(1).map((i) => _chainWindow[i]));
    }
    respondSelectChain(indices.first, generation: generation);
  }

  int? _nextChainIndex(MsgSelectChain msg) {
    if (!_settings.chainMultiSelect || _chainOrder.isEmpty) return null;
    final target = _chainOrder.first;
    final matches = <int>[];
    for (final (i, c) in msg.chains.indexed) {
      if (c.code == target.code &&
          c.flag == target.flag &&
          c.effectDescription == target.effectDescription &&
          c.location.controller == target.location.controller &&
          c.location.location == target.location.location &&
          c.location.sequence == target.location.sequence &&
          (!msg.forced || c.isForced)) {
        matches.add(i);
      }
    }
    if (matches.length != 1) {
      _chainOrder.clear();
      return null;
    }
    _chainOrder.removeAt(0);
    return matches.single;
  }

  void respondSelectChain(int sequence, {int? generation}) => _respond(
    'respondSelectChain',
    CtosGameMsgResponse.selectSingle(sequence),
    generation: generation,
  );

  void respondSelectEffectYn(bool yes, {int? generation}) => _respond(
    'respondSelectEffectYn',
    CtosGameMsgResponse.selectEffectYn(yes ? 1 : 0),
    generation: generation,
  );

  void respondSelectYesNo(bool yes, {int? generation}) => _respond(
    'respondSelectYesNo',
    CtosGameMsgResponse.selectEffectYn(yes ? 1 : 0),
    generation: generation,
  );

  void respondSelectPosition(int position, {int? generation}) => _respond(
    'respondSelectPosition',
    CtosGameMsgResponse.selectPosition(position),
    generation: generation,
  );

  void respondSelectOption(int sequence, {int? generation}) => _respond(
    'respondSelectOption',
    CtosGameMsgResponse.selectOption(sequence),
    generation: generation,
  );

  /// 同一题面要求多个位置时，按玩家点选的顺序一次发送所有三元组。
  void respondPlaceKeys(List<String> keys, {required int generation}) {
    final prompt = state.currentSelect;
    if (prompt is! PlacePrompt ||
        keys.length != prompt.max ||
        keys.toSet().length != keys.length ||
        !prompt.placeTargetKeys.containsAll(keys)) {
      return;
    }
    final options = {for (final o in prompt.options) optionZoneKey(o): o};
    _respond(
      'respondPlaceKeys',
      CtosGameMsgResponse.selectPlaces(keys.map((key) {
        final slot = options[key]!;
        return CtosSelectPlace(
          player: slot.controller,
          zone: slot.zone,
          sequence: slot.sequence,
        );
      })),
      generation: generation,
    );
  }

  void respondSelectPlace(
    int player,
    int zone,
    int sequence, {
    int? generation,
  }) => _respond(
    'respondSelectPlace',
    CtosGameMsgResponse.selectPlace(
      CtosSelectPlace(player: player, zone: zone, sequence: sequence),
    ),
    generation: generation,
  );

  void respondSelectTribute(List<int> sequences, {int? generation}) => _respond(
    'respondSelectTribute',
    CtosGameMsgResponse.selectMulti(sequences),
    generation: generation,
  );

  void respondSelectUnselectCard(int? sequence, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondSelectUnselectCard')) return;
    console.log(
      sequence == null
          ? 'respondSelectUnselectCard: finish/cancel'
          : 'respondSelectUnselectCard: toggle #$sequence',
    );
    if (sequence == null) {
      _sendResponse(CtosGameMsgResponse.selectSingle(-1));
    } else {
      _sendResponse(CtosGameMsgResponse.selectMulti([sequence]));
    }
    _clearSelect();
  }

  /// MSG_SELECT_COUNTER 回包（playerop.cpp:624-637）：
  /// 每卡一个 int16（题面顺序），各值 ≤ 该卡指示物数，
  /// 且总和必须恰好等于需移除总数，否则服务端回 MSG_RETRY。
  /// 本地先行校验，违规直接拒绝并记录日志，避免无谓的往返重试。
  void respondSelectCounter(List<int> counts, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondSelectCounter')) return;
    final select = state.currentSelect;
    if (select is! CounterPrompt) {
      console.log('respondSelectCounter: no active CounterPrompt, ignored');
      return;
    }
    if (counts.length != select.options.length) {
      console.log(
        'respondSelectCounter: expected ${select.options.length} values '
        '(one per card), got ${counts.length}; rejected',
      );
      return;
    }
    var sum = 0;
    for (var i = 0; i < counts.length; i++) {
      final limit = select.options[i].level ?? 0;
      if (counts[i] < 0 || counts[i] > limit) {
        console.log(
          'respondSelectCounter: value ${counts[i]} out of range 0..$limit '
          'for card #$i; rejected',
        );
        return;
      }
      sum += counts[i];
    }
    if (sum != select.counterRequired) {
      console.log(
        'respondSelectCounter: sum $sum != required ${select.counterRequired}; '
        'rejected',
      );
      return;
    }
    _sendResponse(CtosGameMsgResponse.selectCounter(counts));
    _clearSelect();
  }

  /// MSG_SELECT_SUM 回包（playerop.cpp:690-751 select_with_sum_limit）：
  /// bvalue[0] = 含必选卡的总数；bvalue[1..mcount] 为必选占位（引擎不读）；
  /// bvalue[mcount+1..] = 仅相对可选段（state.options）的下标。
  /// selectMulti 的 count 字节即 bvalue[0]，故 payload =
  /// [占位 × mcount, ...可选段下标]。
  void respondSelectSum(List<int> selectableIndices, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondSelectSum')) return;
    final select = state.currentSelect;
    if (select is! SumPrompt) {
      console.log('respondSelectSum: no active SumPrompt, ignored');
      return;
    }
    final seen = <int>{};
    for (final index in selectableIndices) {
      if (index < 0 || index >= select.options.length || !seen.add(index)) {
        console.log(
          'respondSelectSum: invalid indices $selectableIndices for '
          '${select.options.length} selectable cards; rejected',
        );
        return;
      }
    }
    final mcount = select.mustOptions.length;
    final payload = <int>[
      for (var i = 0; i < mcount; i++) 0,
      ...selectableIndices,
    ];
    console.log(
      'respondSelectSum: count=${mcount + selectableIndices.length} '
      '(must=$mcount + selected=${selectableIndices.length}) '
      'exact=${select.sumExact} target=${select.sumTarget} '
      'indices=$selectableIndices',
    );
    _sendResponse(CtosGameMsgResponse.selectMulti(payload));
    _clearSelect();
  }

  void respondSortCard(List<int> indices, {int? generation}) => _respond(
    'respondSortCard',
    CtosGameMsgResponse.sortCard(indices),
    generation: generation,
  );

  void respondAnnounceCard(int code, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondAnnounceCard')) return;
    console.log('respondAnnounceCard: code=$code');
    _sendResponse(CtosGameMsgResponse.selectOption(code));
    _clearSelect();
  }

  void respondAnnounceNumber(int index, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondAnnounceNumber')) return;
    console.log('respondAnnounceNumber: index=$index');
    _sendResponse(CtosGameMsgResponse.selectOption(index));
    _clearSelect();
  }

  void respondAnnounceAttrib(int index, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondAnnounceAttrib')) return;
    console.log('respondAnnounceAttrib: index=$index');
    _sendResponse(CtosGameMsgResponse.selectOption(index));
    _clearSelect();
  }

  void respondAnnounceRace(int index, {int? generation}) {
    if (!_acceptGeneration(generation, 'respondAnnounceRace')) return;
    console.log('respondAnnounceRace: index=$index');
    _sendResponse(CtosGameMsgResponse.selectOption(index));
    _clearSelect();
  }

  Future<List<pkg.CardInfo>> searchAnnounceCards(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) {
      return const <pkg.CardInfo>[];
    }
    final declarable = state.announceCardDeclarableCodes;
    final results = await _dataService.searchCards(trimmed);
    return results
        .where(
          (card) =>
              (declarable == null || declarable.contains(card.code)) &&
              card.name.trim().isNotEmpty &&
              card.alias != card.code,
        )
        .take(50)
        .toList(growable: false);
  }

  /// 加载受限宣言（如抹杀之指名者）的可宣言卡片信息。
  ///
  /// [state.announceCardDeclarableCodes] 为 null 时是自由宣言（任意卡名），
  /// 返回空列表；否则按卡码逐个查询，过滤掉查不到或名字为空的条目，
  /// 按卡码升序返回，供宣言弹窗直接展示可宣言卡列表。
  Future<List<pkg.CardInfo>> loadDeclarableCards() async {
    final declarable = state.announceCardDeclarableCodes;
    if (declarable == null || declarable.isEmpty) {
      return const <pkg.CardInfo>[];
    }
    final cards = <pkg.CardInfo>[];
    for (final code in declarable) {
      final card = await _dataService.getCard(code);
      if (card != null && card.name.trim().isNotEmpty) {
        cards.add(card);
      }
    }
    cards.sort((a, b) => a.code.compareTo(b.code));
    return cards;
  }

  // ──────────────────────────────────────────
  // 选择消息应用
  // ──────────────────────────────────────────

  /// 把手牌/场上可执行行动整理成 idle command 菜单。
  void applyIdleCmd(MsgSelectIdleCmd msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final actions = <IdleAction>[];
    for (final group in msg.commandGroups) {
      for (final option in group.options) {
        actions.add(
          IdleAction(
            effectDescription: option.effectDescription,
            type: group.type,
            sequence: option.response,
            code: option.cardInfo.code,
            controller: option.cardInfo.controller,
            location: option.cardInfo.location,
            locationSequence: option.cardInfo.sequence,
            position: 0,
          ),
        );
      }
    }
    // 注意：action.type 是 IdleCmdType 枚举，早先这里写成 == 5 把一个
    // 枚举和 int 比较，永远为 false，日志里 activateActions 恒为空——
    // 排查「手牌点了没反应」时会被误导成「没解析到可发动动作」。
    final activateDebug = actions
        .where((action) => action.type == IdleCmdType.activate)
        .map(
          (action) =>
              '#${action.sequence} code=${action.code} c=${action.controller} z=${action.location} s=${action.locationSequence}',
        )
        .join(', ');
    console.log(
      'applyIdleCmd: player=${msg.player} summon=${msg.commandGroups[0].options.length} '
      'spSummon=${msg.commandGroups[1].options.length} pos=${msg.commandGroups[2].options.length} '
      'mset=${msg.commandGroups[3].options.length} sset=${msg.commandGroups[4].options.length} '
      'activate=${msg.commandGroups[5].options.length} activateActions=[$activateDebug]',
    );
    state = state.copyWith(
      selectedIdleActions: actions,
      enableBp: msg.enableBp,
      enableEp: msg.enableEp,
      currentSelect: const IdleCmdPrompt(),
      // 指令题面不消费 MSG_HINT 提示（原文案留给后续选择题面），
      // 但槽位元数据仍与题面同一次写入，保证 generation 语义统一。
      hint: null,
      generation: ++_generationCounter,
      cancelable: false,
      selectedOptionIndices: const {},
    );
  }

  /// 把战斗阶段可执行行动整理成 battle command 菜单。
  void applyBattleCmd(MsgSelectBattleCmd msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final actions = <BattleAction>[];
    for (final group in msg.commandGroups) {
      final type = group.type;
      for (final option in group.options) {
        actions.add(
          BattleAction(
            effectDescription: option.effectDescription,
            type: type,
            sequence: option.response,
            code: option.cardInfo.code,
            attackerController: option.cardInfo.controller,
            attackerLocation: option.cardInfo.location,
            attackerSequence: option.cardInfo.sequence,
            attackerPosition: 0,
            directAttack: option.directAttackable,
          ),
        );
      }
    }
    // 与 applyIdleCmd 同一处坑：type 是 BattleCmdType 枚举，不能和 int 比。
    final attackDebug = actions
        .where((action) => action.type == BattleCmdType.attack)
        .map(
          (action) =>
              '#${action.sequence} code=${action.code} c=${action.attackerController} z=${action.attackerLocation} s=${action.attackerSequence} direct=${action.directAttack}',
        )
        .join(', ');
    console.log(
      'applyBattleCmd: player=${msg.player} '
      'activate=${actions.where((a) => a.type == BattleCmdType.activate).length} '
      'attack=${actions.where((a) => a.type == BattleCmdType.attack).length} '
      'attackActions=[$attackDebug] '
      'enableM2=${msg.enableM2} enableEp=${msg.enableEp}',
    );
    state = state.copyWith(
      selectedBattleActions: actions,
      enableM2: msg.enableM2,
      enableEp: msg.enableEp,
      currentSelect: const BattleCmdPrompt(),
      // 指令题面不消费 MSG_HINT 提示，槽位元数据与题面同一次写入。
      hint: null,
      generation: ++_generationCounter,
      cancelable: false,
      selectedOptionIndices: const {},
    );
  }

  /// [zoneCodesOf]：按「控制者 + 区域」取该区已同步卡密（board 的事实）。
  ///
  /// 选择层不持有 board：卡密回查需要的只是这一份列表，由调用方注入。
  SelectOption _materialOption(int code, CardLocation loc) {
    if (code <= 0) {
      final board = ref.read(duelBoardProvider);
      final key = board.fieldCardKey(
        loc.controller,
        loc.location,
        loc.sequence,
      );
      code =
          board.fieldCards[key]?.overlayCodes.elementAtOrNull(
            loc.overlaySequence,
          ) ??
          0;
    }
    return SelectOption(
      code: code,
      controller: loc.controller,
      zone: loc.location,
      sequence: loc.sequence,
      overlaySequence: loc.overlaySequence,
      label: '素材 ${loc.overlaySequence + 1}',
    );
  }

  void applySelectCard(
    MsgSelectCard msg, {
    List<int>? Function(int controller, int zone)? zoneCodesOf,
  }) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (int i = 0; i < msg.count; i++) {
      final loc = msg.locations[i];
      if (loc.isOverlay) {
        options.add(_materialOption(msg.codes[i], loc));
        continue;
      }
      options.add(
        SelectOption(
          // 服务端选卡载荷对候选卡可能下发 code=0；公开区域（墓地/除外/额外）
          // 用本地已同步卡密回查，否则 CardSelector 会渲染成空白占位卡。
          code: resolveSelectOptionCode(
            msg.codes[i],
            loc.sequence,
            zoneCodesOf?.call(loc.controller, loc.location),
          ),
          controller: loc.controller,
          zone: loc.location,
          sequence: loc.sequence,
        ),
      );
    }
    console.log(
      'applySelectCard: min=${msg.min} max=${msg.max} count=${msg.count} options='
      '${List.generate(msg.count, (i) => "#$i code=${options[i].code} c=${options[i].controller} z=${options[i].zone} s=${options[i].sequence}")}',
    );
    _openPrompt(
      CardPrompt(options: options, min: msg.min, max: msg.max),
      cancelable: msg.cancelable != 0,
    );
  }

  // 由房间持有，换局沿用，离开房间随 notifier 销毁。
  // 工具栏/场地快捷菜单调用时写回全局设置（持久化）并立即生效；
  // 设置弹窗改的是同一个 provider，经 build 里的 listen 同步过来。
  void setChainResponseMode(ChainResponseMode mode) {
    ref.read(ygoSettingsProvider.notifier).setChainResponseMode(mode);
    _applyChainResponseMode(mode);
  }

  /// 同一张卡提供多个可连锁效果时，按本次窗口里的选项下标取效果文本。
  String? chainEffectLabel(int index) {
    if (state.currentSelect is! ChainPrompt ||
        index < 0 ||
        index >= _chainWindow.length) {
      return null;
    }
    final desc = _chainWindow[index].effectDescription;
    return desc == 0 ? null : _optionTextFromCache(desc);
  }

  void applySelectChain(MsgSelectChain msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _chainWindow = msg.chains;
    // 官方客户端在无可连锁卡、非强制且非时点提示时直接回传 -1 放弃连锁，
    // 避免弹出空选择器阻塞对局。
    final isEmptyWindow =
        msg.chains.isEmpty && !msg.forced && msg.specialCount != 0x7f;
    if (isEmptyWindow) {
      clearChainOrder();
      console.log('applySelectChain: 无可连锁卡，自动放弃连锁');
      respondSelectChain(-1);
      return;
    }
    final options = <SelectOption>[];
    console.log('applySelectChain: ${msg.chains.length} options');
    for (final chain in msg.chains) {
      options.add(
        SelectOption(
          code: chain.code,
          controller: chain.location.controller,
          zone: chain.location.location,
          // 就地高亮需要真实场上/手牌位置；连锁响应值与选项下标一致，
          // 提交时仍按下标回传。
          sequence: chain.location.sequence,
          // effectDescription 不进题面：选项只承载位置，文案由卡名/效果文本解析。
        ),
      );
    }
    final prompt = ChainPrompt(options: options, min: msg.forced ? 1 : 0);
    final queued = _nextChainIndex(msg);
    if (queued != null) {
      final hint = _pendingSelectHint;
      _pendingSelectHint = null;
      _pendingPlaceCardCode = null;
      respondSelectChain(queued);
      _lastRespondedPrompt = (
        prompt: prompt,
        hint: hint,
        cancelable: !msg.forced,
      );
      return;
    }
    if (state.chainResponseMode != ChainResponseMode.always) {
      final chain = ref.read(duelChainProvider);
      final last = chain.chains.lastOrNull;
      final ownLastLink =
          !chain.chainSealed &&
          last != null &&
          !last.solved &&
          last.controller == myController;
      if (state.chainResponseMode.shouldPass(msg, ownLastLink: ownLastLink)) {
        // 不发布题面，避免 HintBar 闪现。若引擎拒绝，按普通题面手动重答。
        final hint = _pendingSelectHint;
        _pendingSelectHint = null;
        _pendingPlaceCardCode = null;
        respondSelectChain(-1);
        _lastRespondedPrompt = (prompt: prompt, hint: hint, cancelable: true);
        return;
      }
    }
    _openPrompt(prompt, cancelable: !msg.forced);
  }

  void applySelectEffectYn(MsgSelectEffectYn msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _openPrompt(
      EffectYnPrompt(
        options: [
          SelectOption(
            code: msg.code,
            controller: msg.location.controller,
            zone: msg.location.location,
            sequence: msg.location.sequence,
          ),
        ],
      ),
    );
  }

  void applySelectYesNo(MsgSelectYesNo msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _openPrompt(const YesNoPrompt());
  }

  void applySelectPlace(MsgSelectPlace msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    // 待放置卡码由前一个 MSG_HINT selectMessage 缓存（_openPrompt 会统一
    // 消费清空），先取出再进入作答，供自动选位识别连接怪兽。
    final placeCardCode = _pendingPlaceCardCode;
    final options = _placeOptionsFromFieldMask(
      msg.field,
      selectingPlayer: msg.player,
      selectableWhenBitSet: false,
    );
    _openPrompt(PlacePrompt(options: options, min: msg.count, max: msg.count));
    _maybeAutoRespondPlace(options, msg.count, placeCardCode: placeCardCode);
  }

  /// 自动选择放置位置：仅当全局设置（自动选择怪兽/魔陷位置）开启、
  /// 且是「己方」的选位题面时，替玩家选第一个可用空位。
  /// count==1 才自动回包；多位放置（如灵摆刻度）保持手动，
  /// 避免单格回包被服务端 MSG_RETRY。
  ///
  /// 融合、同调、超量、连接优先使用合法的额外怪兽区（先 6 后 5）。
  void _maybeAutoRespondPlace(
    List<SelectOption> options,
    int count, {
    int? placeCardCode,
  }) {
    if (count != 1 || options.isEmpty) return;
    // 非本机玩家的题面在进入作答时已被丢弃：有题面即本机题面。
    if (state.currentSelect == null) return;
    final settings = _settings;
    final first = options.first;
    final auto = first.zone == CARD_ZONE_MZONE
        ? settings.autoMonsterPosition
        : first.zone == CARD_ZONE_SZONE
        ? settings.autoSpellTrapPosition
        : false;
    if (!auto) return;
    var chosen = first;
    final card = placeCardCode == null
        ? null
        : _dataService.getCardCached(placeCardCode);
    final rule = ref.read(duelRoomProvider).roomOptions?.duelRule.value ?? 5;
    final board = ref.read(duelBoardProvider);
    final reserveLinked =
        rule == 4 ||
        board.selfExtraCodes.any(
          (code) => _dataService.getCardCached(code)?.isLink == true,
        );
    // EMZ 中连接怪兽的向下箭头映射到己方主怪兽区。这里只用于偏好，
    // 合法性始终由服务端 options 决定，未知卡片不推测箭头。
    final linked = <int>{};
    for (final existing in board.fieldCards.values) {
      if (existing.controller != first.controller ||
          existing.zone != CARD_ZONE_MZONE ||
          existing.sequence < 5 ||
          (existing.position & POS_FACEUP) == 0)
        continue;
      final info = _dataService.getCardCached(existing.code);
      if (info?.isLink != true) continue;
      final center = existing.sequence == 5 ? 1 : 3;
      final marker = info!.linkMarker;
      if ((marker & 0x1) != 0) linked.add(center - 1);
      if ((marker & 0x2) != 0) linked.add(center);
      if ((marker & 0x4) != 0) linked.add(center + 1);
    }
    if (first.zone == CARD_ZONE_MZONE) {
      final candidates = options
          .where(
            (o) => o.controller == first.controller && o.zone == first.zone,
          )
          .toList();
      int score(SelectOption o) {
        final extra = o.sequence >= 5;
        if (rule <= 3) return extra ? -100 : 10;
        if (card?.isLink == true) {
          if (!extra) return 10;
          // 优先提供更多尚未占用的向下连接落点。
          final center = o.sequence == 5 ? 1 : 3;
          var free = 0;
          for (final pair in [(1, center - 1), (2, center), (4, center + 1)]) {
            if ((card!.linkMarker & pair.$1) != 0 &&
                !board.fieldCards.values.any(
                  (c) =>
                      c.controller == first.controller &&
                      c.zone == CARD_ZONE_MZONE &&
                      c.sequence == pair.$2,
                ))
              free++;
          }
          return 100 + free * 10;
        }
        // MR4 额外卡组怪兽受落点限制；MR5 融合/同调/超量优先主区，
        // 为后续连接或额外卡组表侧灵摆召唤保留额外区。
        if (rule == 4 &&
            (card?.isFusion == true ||
                card?.isSynchro == true ||
                card?.isXyz == true))
          return extra ? 100 : 50;
        return extra
            ? 0
            : 100 - (reserveLinked && linked.contains(o.sequence) ? 50 : 0);
      }

      if (candidates.isNotEmpty) {
        chosen = candidates.first;
        for (final option in candidates.skip(1)) {
          if (score(option) > score(chosen) ||
              (score(option) == score(chosen) &&
                  option.sequence == 6 &&
                  chosen.sequence == 5))
            chosen = option;
        }
      }
    }
    console.log(
      'applySelectPlace: MR$rule auto zone=${chosen.zone} sequence=${chosen.sequence}',
    );
    respondSelectPlace(chosen.controller, chosen.zone, chosen.sequence);
  }

  void applySelectPosition(MsgSelectPosition msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (final position in msg.availablePositions) {
      String label;
      switch (position) {
        case CardPosition.faceupAttack:
          label = '表侧攻击';
          break;
        case CardPosition.facedownAttack:
          label = '里侧攻击';
          break;
        case CardPosition.faceupDefense:
          label = '表侧守备';
          break;
        case CardPosition.facedownDefense:
          label = '里侧守备';
          break;
        default:
          label = position.name;
      }
      options.add(
        SelectOption(code: msg.code, position: position.value, label: label),
      );
    }
    _openPrompt(PositionPrompt(options: options));
  }

  void applySelectTribute(MsgSelectTribute msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (int i = 0; i < msg.count; i++) {
      options.add(
        SelectOption(
          code: msg.codes[i],
          controller: msg.locations[i].controller,
          zone: msg.locations[i].location,
          sequence: msg.locations[i].sequence,
          level: msg.levels[i],
        ),
      );
    }
    _openPrompt(
      TributePrompt(options: options, min: msg.min, max: msg.max),
      cancelable: msg.cancelable != 0,
    );
  }

  /// MSG_SELECT_COUNTER 题面：level = 该卡当前可用指示物数，
  /// counterRequired = 需移除的指示物总数（msg.min）。
  /// 响应编码见 [respondSelectCounter]（playerop.cpp:624-637）。
  void applySelectCounter(MsgSelectCounter msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (int i = 0; i < msg.count; i++) {
      options.add(
        SelectOption(
          code: msg.codes[i],
          controller: msg.locations[i].controller,
          zone: msg.locations[i].location,
          sequence: msg.locations[i].sequence,
          level: msg.counterCounts[i],
        ),
      );
    }
    console.log(
      'applySelectCounter: player=${msg.player} required=${msg.min} '
      'cards=${msg.count} counterCounts=${msg.counterCounts}',
    );
    _openPrompt(CounterPrompt(options: options, counterRequired: msg.min));
  }

  /// MSG_SELECT_SUM 题面（playerop.cpp:690-751）：
  /// options 只含可选段（selectable），必选段（must）进 mustOptions；
  /// level/level2 = 合计参数 o1/o2（o2==0 时 duelink 已归一为 level2==level1，
  /// 这里原样保留，sum_check 按引擎 get_sum_params 语义还原）。
  /// sumTarget = msg.levelSum；sumExact = msg.max == 0。
  /// 响应下标仅相对可选段，见 [respondSelectSum]。
  void applySelectSum(MsgSelectSum msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    SelectOption toOption(MsgSelectSumInfo card) {
      return SelectOption(
        code: card.code,
        controller: card.location.controller,
        zone: card.location.location,
        sequence: card.location.sequence,
        level: card.level1,
        level2: card.level2,
      );
    }

    final mustOptions = msg.mustSelectCards
        .map(toOption)
        .toList(growable: false);
    final options = msg.selectableCards.map(toOption).toList(growable: false);
    console.log(
      'applySelectSum: player=${msg.player} target=${msg.levelSum} '
      'min=${msg.min} max=${msg.max} exact=${msg.max == 0} '
      'must=${mustOptions.length} selectable=${options.length}',
    );
    _openPrompt(
      SumPrompt(
        options: options,
        mustOptions: mustOptions,
        min: msg.min,
        max: msg.max,
        sumTarget: msg.levelSum,
        sumExact: msg.max == 0,
      ),
    );
  }

  void applySortCard(MsgSortCard msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (int i = 0; i < msg.count; i++) {
      options.add(
        SelectOption(
          code: msg.codes[i],
          controller: msg.locations[i].controller,
          zone: msg.locations[i].location,
          sequence: msg.locations[i].sequence,
        ),
      );
    }
    _openPrompt(SortPrompt(options: options, min: msg.count, max: msg.count));
  }

  void applySelectOption(MsgSelectOption msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = [
      for (var index = 0; index < msg.codes.length; index++)
        SelectOption(
          code: cardCodeFromDescriptionValue(msg.codes[index]) ?? 0,
          sequence: index,
          label: _resolveOptionLabel(msg.codes[index], index),
        ),
    ];
    _openPrompt(OptionPrompt(options: options));
    // 卡信息未缓存时同步解析会落空为「选项 N」；进入作答后异步补齐，
    // 到达时按 generation 门卫刷新当前题面的选项文案。
    unawaited(_refreshOptionLabelsAsync(msg.codes));
  }

  /// 解析 MSG_SELECT_OPTION 选项的 desc 值（ocgcore GetDesc 语义）：
  /// - desc < 10000：strings.conf !system 系统文案（如「正面」「反面」）；
  /// - 否则 desc>>4 为卡码、desc&0xf 为 texts.str1~str16 下标
  ///   （脚本 aux.Stringid(code, i) 的效果选项文本）。
  /// 解析不到时兜底「选项 N」。
  String _resolveOptionLabel(int desc, int index) {
    final text = _optionTextFromCache(desc);
    return (text != null && text.isNotEmpty) ? text : '选项 ${index + 1}';
  }

  /// 仅从已就绪的数据源解析文案：系统字符串表 + 卡信息缓存。
  /// 解析不到返回 null（可能卡信息尚未缓存，由异步补齐）。
  String? _optionTextFromCache(int desc) {
    if (desc > 0 && desc < 10000) {
      return _strings.systemString(desc);
    }
    final code = desc >> 4;
    final idx = desc & 0xf;
    if (code < 1000000 || code > 99999999) return null;
    final info = _dataService.getCardCached(code);
    if (info == null) return null;
    if (idx < info.strings.length) return info.strings[idx];
    return null;
  }

  /// 异步补齐选项文案：拉取未缓存的卡信息后，若当前题面仍是同一次
  /// 选项选择（作答槽位的 generation 未变），重写各选项 label。
  Future<void> _refreshOptionLabelsAsync(List<int> descs) async {
    final prompt = state.currentSelect;
    if (prompt is! OptionPrompt) return;
    // 作答槽位序号（generation 已上移到 SelectState 上）。
    final promptGeneration = state.generation;
    // 需要异步拉取的卡码：desc 指向有效卡且缓存未命中。
    final codes = <int>{
      for (final desc in descs)
        if (desc >= 10000 &&
            (desc >> 4) >= 1000000 &&
            (desc >> 4) <= 99999999 &&
            _dataService.getCardCached(desc >> 4) == null)
          desc >> 4,
    };
    if (codes.isEmpty) return;
    for (final code in codes) {
      try {
        await _dataService.getCard(code);
      } catch (e) {
        console.log('applySelectOption: 拉取选项卡信息失败 code=$code: $e');
      }
    }
    final current = state.currentSelect;
    if (current is! OptionPrompt || state.generation != promptGeneration) {
      return; // 题面已关闭或已被新题面取代，丢弃迟到结果
    }
    state = state.copyWith(
      currentSelect: current.copyWith(
        options: [
          for (var index = 0; index < current.options.length; index++)
            SelectOption(
              code: current.options[index].code,
              controller: current.options[index].controller,
              zone: current.options[index].zone,
              sequence: current.options[index].sequence,
              label: _resolveOptionLabel(descs[index], index),
            ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────
  // MSG_ANNOUNCE_CARD 宣言条件（RPN 表达式操作码，ocgcore common.h）
  // ──────────────────────────────────────────
  final int _opcodeIsCode = 0x40000100;
  final int _opcodeOr = 0x40000005;

  /// 解析 MSG_ANNOUNCE_CARD 的 RPN 条件表达式，提取「只能宣言这些卡码」集合。
  ///
  /// 返回 null 表示自由宣言（任意卡名）；否则为可宣言卡码集合。
  /// 仅支持「ISCODE 谓词用 OR 连接」这一最常见形态（禁止令/抹杀之指名者/
  /// 精神崩坏等）；含其它谓词（属性/种族/类型/系列）或其它运算时退回自由
  /// 宣言，由服务端 is_declarable 校验，非法时回 MSG_RETRY。
  Set<int>? _parseAnnounceDeclarableCodes(List<int> codes) {
    // Duel.AnnounceCard(player) 时 select_options = [TRUE] = [1] → 自由宣言。
    if (codes.length == 1 && codes[0] == 1) return null;

    final stack = <int>[];
    final declarable = <int>{};
    var supported = true;

    for (final token in codes) {
      if (token == _opcodeIsCode) {
        // 一元谓词：栈顶是其操作数（卡码）。
        if (stack.isNotEmpty) {
          final operand = stack.removeLast();
          if (operand > 0 && operand < 0x40000000) {
            declarable.add(operand);
          }
        }
        stack.add(1);
      } else if (token == _opcodeOr) {
        if (stack.isNotEmpty) stack.removeLast();
        if (stack.isNotEmpty) stack.removeLast();
        stack.add(1);
      } else if (token < 0x40000000) {
        stack.add(token); // 操作数（卡码等）
      } else {
        // 其它操作码（AND/NOT/NEG/算术/属性/种族/类型/系列等）：
        // 客户端不做完整求值，退回自由宣言。
        supported = false;
      }
    }

    if (!supported || declarable.isEmpty) return null;
    return declarable;
  }

  void applyAnnounceCard(MsgAnnounceCard msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _lastAnnounceCard = msg;
    final declarable = _parseAnnounceDeclarableCodes(msg.codes);
    final player = msg.player;
    final rawLen = msg.codes.length;
    state = state.copyWith(
      announceCardDeclarableCodes: declarable,
      currentSelect: const AnnounceCardPrompt(),
      // 宣言题面不消费 MSG_HINT 提示，槽位元数据与题面同一次写入。
      hint: null,
      generation: ++_generationCounter,
      cancelable: false,
      selectedOptionIndices: const {},
    );
    console.log(
      'applyAnnounceCard: player=$player declarable=$declarable rawLen=$rawLen',
    );
  }

  void applyAnnounceNumber(MsgAnnounceNumber msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _applyAnnounceChoice(
      build: (options) => AnnounceNumberPrompt(options: options),
      player: msg.player,
      options: [
        for (final n in msg.numbers) SelectOption(code: n, label: '$n'),
      ],
      log: 'applyAnnounceNumber: player=${msg.player} numbers=${msg.numbers}',
    );
  }

  /// 把声明位掩码展开为有序的 (code, label) 选项列表。
  List<SelectOption> _announceMaskOptions(
    int available,
    Map<int, String> labels,
  ) {
    final options = <SelectOption>[];
    for (final entry in labels.entries) {
      if (available & entry.key != 0) {
        options.add(SelectOption(code: entry.key, label: entry.value));
      }
    }
    return options;
  }

  /// MSG_ANNOUNCE_ATTRIB 的属性位掩码 → 可读标签（按位值升序）。
  void applyAnnounceAttrib(MsgAnnounceAttrib msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _applyAnnounceChoice(
      build: (options) => AnnounceAttribPrompt(
        options: options,
        requiredCount: msg.min.clamp(1, msg.count > 0 ? msg.count : 1),
      ),
      player: msg.player,
      options: _announceMaskOptions(msg.available, CARD_INFO_ATTRS),
      log:
          'applyAnnounceAttrib: player=${msg.player} available=${msg.available}',
    );
  }

  void applyAnnounceRace(MsgAnnounceRace msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _applyAnnounceChoice(
      build: (options) => AnnounceRacePrompt(
        options: options,
        requiredCount: msg.min.clamp(1, msg.count > 0 ? msg.count : 1),
      ),
      player: msg.player,
      options: _announceMaskOptions(msg.available, CARD_INFO_RACES),
      log: 'applyAnnounceRace: player=${msg.player} available=${msg.available}',
    );
  }

  /// 宣言类题面（数值/属性/种族）的公共进入作答流程。
  /// [build] 负责构造具体变体，公共流程里不做类型判别。
  /// [player] 为题面所有者（msg.player），非本机的题面直接丢弃。
  void _applyAnnounceChoice({
    required SelectPrompt Function(List<SelectOption> options) build,
    required int player,
    required List<SelectOption> options,
    required String log,
  }) {
    // 归属由调用方判定（对手题面不会调进来）。
    state = state.copyWith(
      currentSelect: build(options),
      // 宣言题面不消费 MSG_HINT 提示，槽位元数据与题面同一次写入。
      hint: null,
      generation: ++_generationCounter,
      cancelable: false,
      selectedOptionIndices: const {},
    );
    console.log(log);
  }

  void applySelectUnselectCard(MsgSelectUnselectCard msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    final options = <SelectOption>[];
    for (final card in msg.selectableCards) {
      options.add(
        card.location.isOverlay
            ? _materialOption(card.code, card.location)
            : SelectOption(
                code: card.code,
                controller: card.location.controller,
                zone: card.location.location,
                sequence: card.location.sequence,
              ),
      );
    }
    final initiallySelected = <int>[];
    final selectableCount = options.length;
    for (int i = 0; i < msg.selectedCards.length; i++) {
      final card = msg.selectedCards[i];
      options.add(
        card.location.isOverlay
            ? _materialOption(card.code, card.location)
            : SelectOption(
                code: card.code,
                controller: card.location.controller,
                zone: card.location.location,
                sequence: card.location.sequence,
              ),
      );
      initiallySelected.add(selectableCount + i);
    }
    console.log(
      'applySelectUnselectCard: min=${msg.min} max=${msg.max} '
      'selectable=${msg.selectableCards.length} selected=${msg.selectedCards.length} '
      'finishable=${msg.finishable} cancelable=${msg.cancelable}',
    );
    state = state.copyWith(
      currentSelect: UnselectPrompt(
        options: options,
        min: msg.min,
        max: msg.max,
        finishable: msg.finishable,
        initialSelectedIndices: initiallySelected,
      ),
      // 题面与作答槽位元数据同一次写入（generation 语义统一）。
      hint: null,
      generation: ++_generationCounter,
      cancelable: msg.cancelable,
      // 就地选择模式下同步已勾选项，保证高亮与「完成」门槛一致。
      selectedOptionIndices: {...initiallySelected},
    );
    _preloadSelectImages(state.currentSelect!);
  }

  /// MSG_SELECT_DISFIELD 与 MSG_SELECT_PLACE 共用引擎 field::select_place，
  /// flag 位 置位 = 不可用；回包校验为 `(sel & flag)` 即重试
  /// （playerop.cpp:460-467）。因此与 MSG_SELECT_PLACE 相同：
  /// 仅 flag 未置位的区域可选（selectableWhenBitSet: false）。
  void applySelectDisfield(MsgSelectDisfield msg) {
    // 归属判断收在本层：对手（本地 AI 房）的题面不该进选择层。
    if (msg.player != myController) return;
    _openPrompt(
      PlacePrompt(
        options: _placeOptionsFromFieldMask(
          msg.field,
          selectingPlayer: msg.player,
          selectableWhenBitSet: false,
        ),
        min: msg.count,
        max: msg.count,
      ),
    );
  }

  List<SelectOption> _placeOptionsFromFieldMask(
    int field, {
    required int selectingPlayer,
    required bool selectableWhenBitSet,
  }) {
    final options = <SelectOption>[];
    for (int bit = 0; bit < 32; bit++) {
      final bitSet = (field & (1 << bit)) != 0;
      if (selectableWhenBitSet ? !bitSet : bitSet) {
        continue;
      }
      final decoded = _decodePlaceBit(bit, selectingPlayer: selectingPlayer);
      if (decoded == null) continue;
      options.add(
        SelectOption(
          code: 0,
          controller: decoded.controller,
          zone: decoded.zone,
          sequence: decoded.sequence,
          label: _placeOptionLabel(
            selectingPlayer: selectingPlayer,
            controller: decoded.controller,
            zone: decoded.zone,
            sequence: decoded.sequence,
          ),
        ),
      );
    }
    return options;
  }

  ({int controller, int zone, int sequence})? _decodePlaceBit(
    int bit, {
    required int selectingPlayer,
  }) {
    final opponent = 1 - selectingPlayer;
    if (bit < 8) {
      return (
        controller: selectingPlayer,
        zone: CARD_ZONE_MZONE,
        sequence: bit,
      );
    }
    if (bit < 16) {
      return (
        controller: selectingPlayer,
        zone: CARD_ZONE_SZONE,
        sequence: bit - 8,
      );
    }
    if (bit < 24) {
      return (controller: opponent, zone: CARD_ZONE_MZONE, sequence: bit - 16);
    }
    if (bit < 32) {
      return (controller: opponent, zone: CARD_ZONE_SZONE, sequence: bit - 24);
    }
    return null;
  }

  String _placeOptionLabel({
    required int selectingPlayer,
    required int controller,
    required int zone,
    required int sequence,
  }) {
    final prefix = controller == selectingPlayer ? '我方' : '对方';
    if (zone == CARD_ZONE_MZONE) {
      if (sequence <= 4) {
        return '$prefix 怪兽区 ${sequence + 1}';
      }
      if (sequence == 5) {
        return '$prefix 额外怪兽区 1';
      }
      if (sequence == 6) {
        return '$prefix 额外怪兽区 2';
      }
      return '$prefix 怪兽区 ${sequence + 1}';
    }
    if (zone == CARD_ZONE_SZONE) {
      if (sequence <= 4) {
        return '$prefix 魔陷区 ${sequence + 1}';
      }
      if (sequence == 5) {
        return '$prefix 场地区';
      }
      return '$prefix 魔陷区 ${sequence + 1}';
    }
    return '$prefix 区域 ${sequence + 1}';
  }

  // ──────────────────────────────────────────
  // 就地选择（高亮手牌/场上卡代替 CardSelector 弹窗）
  //
  // 「是否可就地选择 / 可点/已选集合」这类纯派生读取已上移到本文件末尾的
  // provider（selectPromptModeProvider / inlineSelectable* /
  // inlineSelected*）：它们同时依赖题面与战场事实，页面按需 watch 即可，
  // Notifier 只保留带入参的下标回查与写状态的方法。
  // ──────────────────────────────────────────

  /// 点击可放置槽位（场地组件直接回调，key 为 `controller_zone_sequence`）。
  ///
  /// 保持单槽位响应语义：引擎 select_place 在 count>1 时期望
  /// 连续 count 组 (p,l,s)，单槽位回包会触发 MSG_RETRY；
  /// 此处保留单选行为但对 count>1 记录告警（多位放置需专门 UI）。
  void respondSelectPlaceKey(String key, {int? generation}) {
    final select = state.currentSelect;
    if (select is! PlacePrompt) return;
    if (select.max > 1) {
      console.log(
        'respondSelectPlaceKey: PlacePrompt expects ${select.max} slots, '
        'single-slot tap may be retried by server',
      );
    }
    for (final option in select.options) {
      if (zoneKeyOf(option.controller, option.zone, option.sequence) == key) {
        respondSelectPlace(
          option.controller,
          option.zone,
          option.sequence,
          generation: generation,
        );
        return;
      }
    }
  }

  /// 当前 SumPrompt 下已勾选集合是否通过引擎校验
  /// （数量约束 + select_sum_check1 / 精确合计题面判定，
  /// 移植见 states/select_state.dart）。[selectedIndices] 相对可选段
  /// （state.options）。非 SumPrompt 返回 false。
  bool isSumSelectionValid(Set<int> selectedIndices) {
    final select = state.currentSelect;
    if (select is! SumPrompt) return false;
    return sumSelectionIsValid(
      mustOptions: select.mustOptions,
      options: select.options,
      sumTarget: select.sumTarget,
      sumExact: select.sumExact,
      min: select.min,
      max: select.max,
      selectedIndices: selectedIndices,
    );
  }

  /// 是否还能再加选一项：SumPrompt 精确合计题面没有数量上限（合法性由
  /// [isSumSelectionValid] 判定），其余题面按变体自身的 max 限制
  /// （无数量字段的变体为 1）。
  bool _canAddOption(SelectPrompt select, int selectedCount) {
    final (limited, max) = switch (select) {
      SumPrompt(:final sumExact, :final max) => (!sumExact, max),
      CardPrompt(:final max) ||
      PlacePrompt(:final max) ||
      TributePrompt(:final max) ||
      UnselectPrompt(:final max) ||
      SortPrompt(:final max) => (true, max),
      _ => (true, 1),
    };
    return !limited || selectedCount < max;
  }

  /// 多选确认：按选项下标升序提交已勾选的卡。
  /// SumPrompt 先过引擎合计校验，非法组合不提交（避免 MSG_RETRY）。
  void confirmSelect() {
    final select = state.currentSelect;
    if (select == null) return;
    final selected = state.selectedOptionIndices;
    if (select is SumPrompt) {
      if (!isSumSelectionValid(selected)) {
        console.log(
          'confirmInlineSelect: SUM selection $selected does not satisfy '
          'target=${select.sumTarget} exact=${select.sumExact}, ignored',
        );
        return;
      }
      respondSelectSum(selected.toList()..sort());
      return;
    }
    if (!state.inlineSelectCanConfirm) return;
    respondMulti(selected.toList()..sort());
  }

  /// 解除选择（unselect）的「完成」：向服务端确认当前勾选结果。
  void finishUnselect() {
    final select = state.currentSelect;
    if (select is! UnselectPrompt || !state.inlineSelectCanConfirm) {
      return;
    }
    respondSelectUnselectCard(null);
  }

  /// 取消当前就地选择（等价于弹窗的「取消」）。
  ///
  /// 引擎取消语义：可取消题面回 -1 即被接受
  /// （playerop.cpp:271-275 select_card 响应分支：
  /// `returns.ivalue[0] == -1 && cancelable` → 通过；
  /// select_chain / select_unselect_card 同样以 -1 表示放弃）。
  /// 因此 min>=1 的可取消题面一律回 selectSingle(-1)，
  /// 而不是空 selectMulti（空列表会被引擎当成 0 张选择而 MSG_RETRY）。
  /// min==0 的题面空选择本身即合法应答，保持空列表行为。
  ///
  /// 可取消性读作答槽位（[SelectState.cancelable]），不是题面字段。
  void cancelSelect() {
    final select = state.currentSelect;
    if (select == null || !state.cancelable) return;
    switch (select) {
      case ChainPrompt():
        respondSelectChain(-1);
      case UnselectPrompt():
        respondSelectUnselectCard(null);
      default:
        // min==0 的题面空选择本身即合法应答（无数量字段的变体为 -1，按单选处理）。
        if (select.min == 0) {
          respondSelectCard(const []);
        } else {
          _sendResponse(CtosGameMsgResponse.selectSingle(-1));
          _clearSelect();
        }
    }
  }

  /// 就地选择点选：按候选项的卡槽 key（controller_zone_sequence）作答。
  ///
  /// 手牌也用同一套卡槽 key（controller_zone_sequence），因此一个入口就覆盖
  /// 手牌与场上卡。返回 false 表示该位置不在本题的候选项内（没有题面、或
  /// 这张卡不是候选），调用方据此回退为「仅检视卡片」。
  bool respondSelect(String zoneKey) {
    final options = optionsOf(state.currentSelect);
    for (var index = 0; index < options.length; index++) {
      if (optionZoneKey(options[index]) == zoneKey) {
        return _answerTap(index);
      }
    }
    return false;
  }

  /// 按当前题面语义作答已命中的候选项。
  bool _answerTap(int index) {
    final select = state.currentSelect;
    if (select == null) return false;
    switch (select) {
      case ChainPrompt():
        // 连锁：点卡即发动，响应为选项下标（与 response 一一对应）。
        respondSelectChain(index);
        return true;
      case UnselectPrompt():
        // 解除选择：点卡即向服务端切换勾选状态。
        respondSelectUnselectCard(index);
        return true;
      default:
        break;
    }
    // 单选（min==max==1）：点卡即提交；多选：本地勾选后由确认按钮提交。
    // 数量上下限由题面变体自己给出；null 表示该变体没有数量字段（继承基类默认），按单选处理。
    final effectiveMin = select.min ?? 1;
    final effectiveMax = select.max ?? 1;
    if (effectiveMin == 1 && effectiveMax == 1) {
      respondMulti([index]);
    } else {
      _toggleOption(index);
    }
    return true;
  }

  /// 多选模式下切换某选项的勾选状态。
  ///
  /// 数量上限仅对非精确合计题面生效（limit = max，引擎对可选段的约束即
  /// max；必选段另计）；精确合计（sumExact）没有数量上限，合法性由
  /// [isSumSelectionValid] 判定。
  void _toggleOption(int index) {
    final select = state.currentSelect;
    if (select == null) return;
    final next = {...state.selectedOptionIndices};
    if (next.contains(index)) {
      next.remove(index);
    } else if (_canAddOption(select, next.length)) {
      next.add(index);
    }
    state = state.copyWith(selectedOptionIndices: next);
  }

  /// 按当前题面类型把多选下标编码为对应的响应消息。
  void respondMulti(List<int> indices) {
    switch (state.currentSelect) {
      case TributePrompt():
        respondSelectTribute(indices);
      case SumPrompt():
        respondSelectSum(indices);
      default:
        respondSelectCard(indices);
    }
  }
}

// ──────────────────────────────────────────
// 题面呈现派生 Provider
//
// 「呈现方式 / 就地选择 / 放置 / 弹窗」这些派生读取放这里（与 Notifier 同
// 文件），页面只消费结果，不再各自判断互斥关系。与 Notifier 的分工：
// - 「这道题是哪种题」的知识（能否就地选择 / 数量上下限 / 可确认条件 /
//   兜底文案 / 可放置槽位）在各 SelectPrompt 变体自己身上；
// - 需要读 DuelBoardState（myController / fieldCards）的聚合才用 ref.watch
//   取快照，其余只订阅 selectProvider。
//
// 实现函数一律只接收数据（SelectState / int / String），不接收 Ref 或
// provider：ref.watch 全部留在下面的 Provider 闭包里，派生逻辑因此可以
// 直接单测，也看不出订阅关系。
//
// 手写 Provider 必须显式声明 dependencies（列出所有 ref.watch/read 的
// 房间级 provider），否则会解析到根容器而不是房间 scope，详见
// action_menu_provider.dart 文件头的维护约定。
// ──────────────────────────────────────────

/// 选择提示的统一呈现方式：页面只消费该结果插入 SelectPromptLayer，
/// 不再各自判断放置/就地/模态的互斥关系。
///
/// 优先级：
/// 1. 无题面或阶段指令题面（由阶段菜单处理）→ none；
/// 2. 放置选择 → place（即使可用槽位为空也走 place，见实现注释）；
/// 3. 可就地选择 → inline；
/// 4. 其余 → modal。
final selectPromptModeProvider = Provider<SelectPromptMode>(
  (ref) => _selectPromptMode(
    ref.watch(selectProvider),
    ref.watch(duelBoardProvider),
    ref.watch(ygoSettingsProvider.select((s) => s.chainMultiSelect)),
  ),
  dependencies: [selectProvider, duelBoardProvider, ygoSettingsProvider],
);

/// 就地选择中可点击的己方手牌下标。
final inlineSelectableHandSequencesProvider = Provider<Set<int>>(
  (ref) => ref.watch(selectPromptModeProvider) == SelectPromptMode.inline
      ? handSequencesOf(
          optionsOf(ref.watch(selectProvider).currentSelect),
          ref.watch(duelBoardProvider.select((b) => b.myController)),
        )
      : const {},
  dependencies: [selectPromptModeProvider, selectProvider, duelBoardProvider],
);

/// 就地选择中可点击的场上卡 key（controller_zone_sequence）。
final inlineSelectableFieldKeysProvider = Provider<Set<String>>(
  (ref) => ref.watch(selectPromptModeProvider) == SelectPromptMode.inline
      ? fieldKeysOf(optionsOf(ref.watch(selectProvider).currentSelect))
      : const {},
  dependencies: [selectPromptModeProvider, selectProvider],
);

/// 已选下标 → 选项（越界下标丢弃）。
Iterable<SelectOption> _selectedOptions(SelectState select) sync* {
  final options = optionsOf(select.currentSelect);
  for (final index in select.selectedOptionIndices) {
    if (index < options.length) yield options[index];
  }
}

/// 就地选择中已勾选的手牌下标（用于高亮样式）。
final inlineSelectedHandSequencesProvider = Provider<Set<int>>(
  (ref) => handSequencesOf(
    _selectedOptions(ref.watch(selectProvider)),
    ref.watch(duelBoardProvider.select((b) => b.myController)),
  ),
  dependencies: [selectProvider, duelBoardProvider],
);

/// 就地选择中已勾选的场上卡 key（用于高亮样式）。
final inlineSelectedFieldKeysProvider = Provider<Set<String>>(
  (ref) => fieldKeysOf(_selectedOptions(ref.watch(selectProvider))),
  dependencies: [selectProvider],
);

/// 当前为放置选择时的可放置槽位 key 集合，供场地组件直接高亮对应槽位。
///
/// 槽位推导在 PlacePrompt.placeTargetKeys（其余变体为空集），这里只做
/// 空状态兜底的薄封装；不需要场地事实，故只依赖 selectProvider。
final placeTargetFieldKeysProvider = Provider<Set<String>>(
  (ref) => ref.watch(selectProvider).currentSelect?.placeTargetKeys ?? const {},
  dependencies: [selectProvider],
);

// ──────────────────────────────────────────
// 派生 Provider 的实现（只吃数据，不吃 Ref）
// ──────────────────────────────────────────

SelectPromptMode _selectPromptMode(
  SelectState select,
  DuelBoardState board,
  bool chainMultiSelect,
) {
  final currentSelect = select.currentSelect;
  // 阶段指令题面由阶段菜单/场上操作处理，不出选择提示。
  if (currentSelect == null || select.hasPhaseCommand) {
    return SelectPromptMode.none;
  }
  // place 一律走 place 提示层：即使可用槽位为空（如 EMZ 被共享占用、
  // 服务端位图异常导致 options 被清空），也只显示放置提示，不能落入
  // modal 的黑色遮罩，否则整页无法交互。
  if (currentSelect is PlacePrompt) {
    return SelectPromptMode.place;
  }
  // 就地选择：题面变体支持就地选择，且所有选项都落在己方手牌或双方场上
  // （怪兽/魔陷区）的可见位置——后者要读场地事实，是这里唯一依赖 board 的
  // 判定。
  return resolveInlineSelectActive(
        currentSelect,
        board,
        chainMultiSelect: chainMultiSelect,
      )
      ? SelectPromptMode.inline
      : SelectPromptMode.modal;
}

/// 就地选择可用性：题面变体支持就地选择，且所有选项都落在可直接点击的
/// 区域（己方手牌 / 双方场上实际存在的卡）。
///
/// 连锁题在开启「连锁多选」且候选多于 1 个时走弹窗队列；关闭多选时
/// 直接在场地/手牌上点选发动。
bool resolveInlineSelectActive(
  SelectPrompt? select,
  DuelBoardState board, {
  bool chainMultiSelect = false,
}) {
  if (select == null || !select.supportsInlineSelect) return false;
  final options = optionsOf(select);
  if (options.isEmpty) return false;
  if (select is ChainPrompt && chainMultiSelect && options.length > 1) {
    return false;
  }
  return options.every((option) => _isInlineVisibleOptionIn(option, board));
}

bool _isInlineVisibleOptionIn(SelectOption option, DuelBoardState board) {
  if (option.overlaySequence != null) return false;
  if (isMyHandOption(option, board.myController)) return true;
  if (isOnFieldZone(option)) {
    return board.fieldCards.containsKey(optionZoneKey(option));
  }
  // 卡组、墓地、额外、除外等区域不可直接点击，应通过弹窗选择。
  return false;
}

/// 选卡选项卡密回查：服务端 MSG_SELECT_CARD 载荷对候选卡可能下发 code=0，
/// 客户端需按位置回查本地已同步的公开区域卡密（墓地/除外/额外）。
///
/// - code>0 直接返回原值；
/// - 卡组/手牌（zoneCodeListFor 返回 null）保持 0：卡背占位；
/// - 场上卡不在此回查（由内联点选承载）。
int resolveSelectOptionCode(int code, int sequence, List<int>? zoneCodes) {
  if (code > 0) return code;
  if (zoneCodes == null || sequence < 0 || sequence >= zoneCodes.length) {
    return code;
  }
  final resolved = zoneCodes[sequence];
  return resolved > 0 ? resolved : code;
}

// ──────────────────────────────────────────
// 场地高亮（由选择窗口派生）
// ──────────────────────────────────────────

/// 当前窗口下，墓地/除外/额外中「有可发动/可召唤卡」的区域 key 集合，
/// 用于场地上的可发动区域高亮提醒（智能打牌反馈：墓效/额外召唤提示）。
///
/// 仅覆盖主阶段 idle 指令窗口：战斗指令窗口（MSG_SELECT_BATTLE_CMD）的
/// action 是攻击，attacker 均在场上，不涉及墓地/除外/额外发动；
/// 战斗中的快速效果走 MSG_SELECT_CHAIN，属另一套交互，不在此处理。
///
/// 放在本文件而不是单独的 zone_highlight_provider：它和
/// [inlineSelectableHandSequencesProvider] / [inlineSelectableFieldKeysProvider]
/// 是同一族「从选择窗口派生的高亮集合」，一处维护才看得出先后关系。
final activatableZoneKeysProvider = Provider<Set<String>>(
  (ref) => _activatableZoneKeys(ref),
  dependencies: [duelBoardProvider, selectProvider],
);

Set<String> _activatableZoneKeys(Ref ref) {
  // 只用到 myController，按字段收窄订阅。
  final myController = ref.watch(
    duelBoardProvider.select((s) => s.myController),
  );
  final select = ref.watch(selectProvider);
  if (!select.hasIdleCommand || !select.hasActivePrompt) {
    return const {};
  }
  final result = <String>{};
  for (final action in select.selectedIdleActions) {
    final prefix = locationToZonePrefix(action.location);
    if (prefix == null) continue;
    final owner = action.controller == myController ? 'self' : 'opp';
    result.add('${owner}_$prefix');
  }
  return result;
}
