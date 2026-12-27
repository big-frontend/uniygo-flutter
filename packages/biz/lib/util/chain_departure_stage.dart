import 'package:biz/duel/states/duel_board_state.dart';
import 'package:biz/duel/states/duel_chain_state.dart';
import 'package:biz/duel/states/field_card.dart';
import 'package:biz/util/field_zone_key.dart';
import 'package:duelink/duelink.dart'
    show
        CARD_ZONE_DECK,
        CARD_ZONE_EXTRA,
        CARD_ZONE_FZONE,
        CARD_ZONE_GRAVE,
        CARD_ZONE_HAND,
        CARD_ZONE_MZONE,
        CARD_ZONE_REMOVED,
        CARD_ZONE_SZONE;

/// 连锁失败类型按显示目标拆分后的映射（与连锁序号映射同 key 空间）。
typedef ChainFailureMaps = ({
  Map<String, ChainFailure> field,
  Map<int, ChainFailure> selfHand,
  Map<int, ChainFailure> oppHand,
});

/// 连锁演出暂存：**发动的代价/离场先压住，等这一环的成败落定再走**。
///
/// 协议现实：手牌/场上的卡发动效果时，作为代价（送墓/除外/回卡组…）的
/// MSG_MOVE 紧跟 MSG_CHAINING 到达——此时连锁还没结算，甚至还没轮到对手
/// 应答。直接按快照渲染会让卡「话没说完就飞走」：连锁角标、BAN 覆盖层
/// （发动被无效 / 效果被无效）在它身上根本来不及出现。
///
/// 这里只负责**表现**：权威 boardState 仍即时更新（选择/判定不受影响），
/// 展示用的 [displayBoard] 把「连锁组建期离场」的卡暂时留在原位：
/// - 是连锁环本人：等该环 [ChainLink.solved] 或 [ChainLink.failure] 出现，
///   正常结算完成留一小段停顿后放行；已确定失败的环下一帧立即放行，
///   由调用方把失败类型带进飞行/离场动画，途中继续显示 BAN 覆盖层，
///   到目的地才隐藏（不再原地干等 0.9s）；
/// - 非环的代价卡（解放/丢弃的素材等）：进入结算（chainSealed）后放行；
/// - 连锁结束（chains 清空）：没有失败标记的快速放行；有失败标记的立即放行。
///
/// 放行前清理离场卡的失败标记，再把 [CardMoveEvent] 交还调用方补播飞牌，
/// 并通过 [takeReleasedMark] / [releasedFieldMarkFor] 提供沿途 BAN 与连锁序号。
/// 留在原位的卡仍保留 sticky（[failureHoldSeconds]），不会随 CHAIN_END 秒消。
class ChainDepartureStage {
  /// 展示用棋盘（只暂存了卡位/手牌/牌堆计数，其余同权威状态）。
  DuelBoardState displayBoard = const DuelBoardState();

  DuelBoardState _authBoard = const DuelBoardState();
  DuelChainState _chain = const DuelChainState();
  final List<_HeldDeparture> _held = [];
  final List<CardMoveEvent> _releasedMoves = [];

  /// 放行移动携带的连锁标记（BAN + 连锁序号）：移动途中继续显示，落地隐藏。
  final Map<int, ChainMoveMark> _releasedMarks = {};

  /// 场上离场移动的连锁标记：按源槽位 key 给 room3 的离场补间读取。
  final Map<String, ChainMoveMark> _releasedFieldMarks = {};

  /// 被暂存、由放行时补播的移动事件 id。
  final Set<int> _deferredMoveIds = {};

  /// 本轮连锁期间**新出现**的场上卡（如被无效召唤的怪兽）：它们若在
  /// 同一轮连锁内马上离场，也要等连锁结束再走（否则召唤动画/无效结果
  /// 还没看清就没了）。
  final Set<String> _chainAppearedKeys = {};

  /// 失败标记 sticky 表（key 空间同场槽 / 手牌下标）。
  final Map<String, _StickyFailure> _fieldFailures = {};
  final Map<(int, int), _StickyFailure> _handFailures = {};
  // 同轮连锁的后续快照仍含旧失败环，不能把已离场的场上/手牌卡标记重新
  // 挂回源槽位。
  final Set<(int, int, int)> _departedFailureLocations = {};

  /// 链结束后的短时缓存：成功结算的连锁卡若在 CHAIN_END 之后才移出，
  /// 仍能在离场途中带回它的连锁序号。
  final Map<(int, int, int), _RecentSolvedLink> _recentSolvedLinks = {};
  static (int, int, int) _location(int c, int zone, int seq) =>
      zone & CARD_ZONE_FZONE != 0 ? (c, CARD_ZONE_SZONE, 5) : (c, zone, seq);

  bool _departed(ChainLink link) => _departedFailureLocations.contains(
    _location(link.controller, link.zone, link.sequence),
  );

  /// 只隐藏离场环的显示目标，保留数组下标，其他环的序号不变。
  List<ChainLink?> get displayChains {
    if (_chain.chains.isEmpty) {
      final visible = <ChainLink?>[];
      for (final held in _held) {
        final index = held.linkIndex;
        if (index == null || held.failedLink == null) continue;
        while (visible.length <= index) {
          visible.add(null);
        }
        visible[index] = held.failedLink;
      }
      return visible;
    }
    return [for (final link in _chain.chains) _departed(link) ? null : link];
  }

  static String _pileKey(int controller, int zone, int my) {
    final side = controller == my ? 'self' : 'opp';
    final suffix = switch (zone) {
      CARD_ZONE_GRAVE => 'grave',
      CARD_ZONE_REMOVED => 'removed',
      CARD_ZONE_EXTRA => 'extra',
      CARD_ZONE_DECK => 'deck',
      _ => throw ArgumentError.value(zone),
    };
    return '${side}_$suffix';
  }

  double _now = 0;

  /// 连锁结束且无失败时的快速放行。
  static const double endLinger = 0.12;

  /// 非环代价卡：进入结算后放行。
  static const double costLinger = 0.3;

  /// 失败标记 sticky 时长。
  static const double failureHoldSeconds = 2.4;

  /// 防止协议异常把卡永久钉在原位。
  static const double maxHoldSeconds = 8.0;

  /// 清空暂存（新对局 / 重连回退）。
  void reset() {
    _held.clear();
    _releasedMoves.clear();
    _releasedMarks.clear();
    _releasedFieldMarks.clear();
    _recentSolvedLinks.clear();
    _deferredMoveIds.clear();
    _chainAppearedKeys.clear();
    _fieldFailures.clear();
    _handFailures.clear();
    _departedFailureLocations.clear();
    _authBoard = const DuelBoardState();
    _chain = const DuelChainState();
    displayBoard = const DuelBoardState();
    _now = 0;
  }

  /// 该移动事件已并入暂存（会在放行时补播）时返回 true 并消费。
  bool takeDeferredMoveEvent(CardMoveEvent event) =>
      _deferredMoveIds.remove(event.id);

  /// 取走某次放行移动携带的连锁标记（null = 非连锁卡离场）。
  ChainMoveMark? takeReleasedMark(int eventId) =>
      _releasedMarks.remove(eventId);

  /// 某源槽位本次放行携带的连锁标记（供场内离场补间读取）。
  ChainMoveMark? releasedFieldMarkFor(String zoneKey) =>
      _releasedFieldMarks[zoneKey];

  /// 当前 sticky 失败映射（卡面 BAN 覆盖层用；不随 CHAIN_END 立刻清空）。
  ChainFailureMaps failureMaps(int myController) {
    final field = <String, ChainFailure>{};
    final selfHand = <int, ChainFailure>{};
    final oppHand = <int, ChainFailure>{};
    _fieldFailures.forEach((key, sticky) {
      field[key] = sticky.failure;
    });
    _handFailures.forEach((key, sticky) {
      final (controller, sequence) = key;
      if (controller == myController) {
        selfHand[sequence] = sticky.failure;
      } else {
        oppHand[sequence] = sticky.failure;
      }
    });
    return (field: field, selfHand: selfHand, oppHand: oppHand);
  }

  /// 权威快照更新时调用；返回值标记本次提交是否需要重刷展示层。
  ChainStageUpdate update({
    required DuelBoardState board,
    required DuelChainState chain,
  }) {
    final prevBoard = _authBoard;
    var failureChanged = false;
    _releasedFieldMarks.clear();

    // 新对局 / controller 变化 / tick 回退：整体重置。
    if (_authBoard != const DuelBoardState() &&
        (board.myController != prevBoard.myController ||
            board.cardMoveTick < prevBoard.cardMoveTick)) {
      reset();
      _authBoard = board;
      _chain = chain;
      final changed = _recomputeDisplay();
      return ChainStageUpdate(displayChanged: changed, failureChanged: true);
    }

    // 新对局 / 场地清空：不保留上一局暂存的卡与失败标记。
    if (board.cardMoveTick == 0 &&
        board.fieldCards.isEmpty &&
        board.selfHand.isEmpty &&
        board.opponentHand.isEmpty &&
        chain.chains.isEmpty &&
        (_held.isNotEmpty ||
            _fieldFailures.isNotEmpty ||
            _handFailures.isNotEmpty)) {
      reset();
      _authBoard = board;
      _chain = chain;
      final changed = _recomputeDisplay();
      return ChainStageUpdate(displayChanged: changed, failureChanged: true);
    }

    // 新的一轮连锁开始：上一轮的失败标记不再粘在新卡上。
    if (_chain.chains.isEmpty && chain.chains.isNotEmpty) {
      _departedFailureLocations.clear();
      _recentSolvedLinks.clear();
      if (_fieldFailures.isNotEmpty || _handFailures.isNotEmpty) {
        _fieldFailures.clear();
        _handFailures.clear();
        failureChanged = true;
      }
    } else if (_chain.chains.isNotEmpty && chain.chains.isEmpty) {
      // 链刚结束：短时记住各环的序号，兼容成功卡在 CHAIN_END 后才移出的时序。
      for (var i = 0; i < _chain.chains.length; i++) {
        final link = _chain.chains[i];
        _recentSolvedLinks[_location(
          link.controller,
          link.zone,
          link.sequence,
        )] = _RecentSolvedLink(
          code: link.code,
          chainNumber: i + 1,
          expireAt: _now + 1.5,
        );
      }
    }

    // 1) 吸收链环失败 → sticky（失败存在时每轮刷新停留时间）。
    for (var i = 0; i < chain.chains.length; i++) {
      final link = chain.chains[i];
      final failure = link.failure;
      if (failure != null && _recordFailure(link, failure, board, i + 1)) {
        failureChanged = true;
      }
    }

    // 2) 记录本轮连锁中新出现的场上卡（用于结算期「刚登场就被无效送墓」
    //    的暂存）；随后处理离场暂存。
    var displayChanged = false;
    final move =
        board.cardMoveTick != prevBoard.cardMoveTick &&
            board.cardMoveEvent?.fromOverlay != true
        ? board.cardMoveEvent
        : null;
    // 手牌和额外卡组正常入场不属于离场代价。保留已确认无效的停留。
    final entering =
        move != null &&
        _isFieldZone(move.toLocation) &&
        ((move.fromLocation == CARD_ZONE_EXTRA &&
                _fieldFailures[_pileKey(
                          move.fromController,
                          CARD_ZONE_EXTRA,
                          board.myController,
                        )]
                        ?.sequence !=
                    move.fromSequence) ||
            (move.fromLocation == CARD_ZONE_HAND &&
                !_handFailures.containsKey((
                  move.fromController,
                  move.fromSequence,
                ))));
    if (move != null && !entering) {
      displayChanged |= _captureLinkedMove(prevBoard, chain, move);
    }
    if (!identical(prevBoard, board) && chain.chains.isNotEmpty) {
      for (final entry in board.fieldCards.entries) {
        final old = prevBoard.fieldCards[entry.key];
        if (old == null || old.code != entry.value.code) {
          _chainAppearedKeys.add(entry.key);
        }
      }

      if (!entering && !displayChanged && !chain.chainSealed) {
        // 连锁组建期：任何场上/手牌离场（发动代价）都先压住。
        displayChanged |= _captureDepartures(
          prevBoard,
          board,
          chain,
          move,
          chainWasEmpty: _chain.chains.isEmpty,
        );
      } else if (!entering && !displayChanged) {
        // 结算期：只压住本轮连锁里刚出现又马上离场的卡（例如召唤被无效）。
        displayChanged |= _captureResolutionDepartures(
          prevBoard,
          board,
          chain,
          move,
        );
      }
    }

    _authBoard = board;
    _chain = chain;

    if (move != null && !_held.any((held) => held.moveEvent?.id == move.id)) {
      failureChanged |= _clearDepartureFailure(
        move.fromController,
        move.fromLocation,
        move.fromSequence,
      );
    }

    // 3) 刷新放行条件（已失败/已结算/连锁结束/进入结算）。
    _refreshReleases(chain.chains.isEmpty);

    displayChanged |= _recomputeDisplay();
    if (chain.chains.isEmpty) _chainAppearedKeys.clear();
    return ChainStageUpdate(
      displayChanged: displayChanged,
      failureChanged: failureChanged,
    );
  }

  bool _recordFailure(
    ChainLink link,
    ChainFailure failure,
    DuelBoardState board,
    int chainNumber,
  ) {
    var changed = false;
    var zone = link.zone;
    var sequence = link.sequence;
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    if (_departed(link)) {
      return false;
    }
    final expireAt = _now + failureHoldSeconds;
    if (zone == CARD_ZONE_HAND) {
      final key = (link.controller, link.sequence);
      final prev = _handFailures[key];
      if (prev == null || prev.failure != failure) changed = true;
      _handFailures[key] = _StickyFailure(
        failure,
        expireAt,
        sequence,
        chainNumber,
      );
      return changed;
    }
    if ((zone & (CARD_ZONE_MZONE | CARD_ZONE_SZONE)) != 0) {
      final key = zoneKeyOf(link.controller, zone, sequence);
      final prev = _fieldFailures[key];
      if (prev == null || prev.failure != failure) changed = true;
      _fieldFailures[key] = _StickyFailure(
        failure,
        expireAt,
        sequence,
        chainNumber,
      );
      return changed;
    }
    // 墓地/除外/额外/卡组：堆标签 key（BAN 仍能画在堆顶代表卡上）。
    if (_isPileZone(zone)) {
      final label = _pileKey(link.controller, zone, board.myController);
      final prev = _fieldFailures[label];
      if (prev == null || prev.failure != failure) changed = true;
      _fieldFailures[label] = _StickyFailure(
        failure,
        expireAt,
        sequence,
        chainNumber,
      );
    }
    return changed;
  }

  bool _clearDepartureFailure(int controller, int zone, int sequence) {
    if ((zone & CARD_ZONE_FZONE) != 0) {
      zone = CARD_ZONE_SZONE;
      sequence = 5;
    }
    _departedFailureLocations.add((controller, zone, sequence));
    if (_isPileZone(zone)) {
      final key = _pileKey(controller, zone, _authBoard.myController);
      if (_fieldFailures[key]?.sequence != sequence) return false;
      return _fieldFailures.remove(key) != null;
    }
    if (zone == CARD_ZONE_HAND) {
      return _handFailures.remove((controller, sequence)) != null;
    }
    final key = switch (zone) {
      CARD_ZONE_MZONE ||
      CARD_ZONE_SZONE => zoneKeyOf(controller, zone, sequence),
      _ => null,
    };
    return key != null && _fieldFailures.remove(key) != null;
  }

  /// 处理结算期离场和牌堆离场。MOVE 也可能先于无效通知到达。
  bool _captureLinkedMove(
    DuelBoardState prev,
    DuelChainState chain,
    CardMoveEvent move,
  ) {
    final loc = _location(
      move.fromController,
      move.fromLocation,
      move.fromSequence,
    );
    final (c, z, i) = loc;
    if (_departedFailureLocations.contains(loc) ||
        _held.any(
          (h) => _location(h.controller, h.originZone, h.sequence) == loc,
        )) {
      return false;
    }
    final index = chain.chains.lastIndexWhere(
      (link) =>
          _location(link.controller, link.zone, link.sequence) == loc &&
          (link.code <= 0 || move.code <= 0 || link.code == move.code),
    );
    final key = _isPileZone(z)
        ? _pileKey(c, z, prev.myController)
        : zoneKeyOf(c, z, i);
    final sticky = z == CARD_ZONE_HAND
        ? _handFailures[(c, i)]
        : _fieldFailures[key];
    final stickyValid =
        sticky != null && sticky.expireAt > _now && sticky.sequence == i;
    final recentChainNumber = index < 0 && !stickyValid
        ? _takeRecentChainNumber(loc, move.code)
        : null;
    if (index < 0 && !stickyValid && recentChainNumber == null) {
      return false;
    }
    final _HeldDeparture held;
    if (z == CARD_ZONE_HAND) {
      final hand = c == prev.myController ? prev.selfHand : prev.opponentHand;
      if (i < 0 || i >= hand.length) return false;
      held = _HeldDeparture.hand(controller: c, sequence: i, code: hand[i]);
    } else if (_isFieldZone(z)) {
      final card = prev.fieldCards[key];
      if (card == null) return false;
      held = _HeldDeparture.field(key: key, card: card);
    } else if (_isPileZone(z)) {
      final codes = prev.zoneCodeListFor(c, z);
      held = _HeldDeparture.pile(
        controller: c,
        originZone: z,
        sequence: i,
        fieldKey: key,
        code: codes != null && i >= 0 && i < codes.length ? codes[i] : 0,
      );
    } else {
      return false;
    }
    _attachMove(held, move);
    if (held.moveEvent == null) return false;
    held.destination = (controller: move.toController, zone: move.toLocation);
    if (index >= 0) {
      held.linkIndex = index;
      held.chainNumber = index + 1;
      if (chain.chains[index].failure != null) {
        held.failedLink = chain.chains[index];
      }
    } else if (stickyValid) {
      held.chainNumber = sticky.chainNumber;
    } else if (recentChainNumber != null) {
      held.chainNumber = recentChainNumber;
    }
    if (stickyValid ||
        recentChainNumber != null ||
        (index >= 0 &&
            (chain.chains[index].failure != null ||
                chain.chains[index].solved))) {
      // 成败已确定：下一帧立刻带着 BAN / 连锁序号起飞，不再原地停留。
      held.releasing = true;
      held.releaseIn = 0;
    }
    _held.add(held);
    return true;
  }

  int? _takeRecentChainNumber((int, int, int) loc, int code) {
    final recent = _recentSolvedLinks[loc];
    if (recent == null || recent.expireAt <= _now) return null;
    if (recent.code > 0 && code > 0 && recent.code != code) return null;
    _recentSolvedLinks.remove(loc);
    return recent.chainNumber;
  }

  bool _captureDepartures(
    DuelBoardState prev,
    DuelBoardState board,
    DuelChainState chain,
    CardMoveEvent? moveEvent, {
    required bool chainWasEmpty,
  }) {
    var changed = false;
    // 场上卡消失（只处理场上卡区：怪兽/魔陷/场地）。
    for (final entry in prev.fieldCards.entries) {
      final card = entry.value;
      if (!_isFieldZone(card.zone)) continue;
      final now = board.fieldCards[entry.key];
      if (now != null && now.code == card.code) continue;
      if (_held.any((h) => !h.isHand && h.fieldKey == entry.key)) continue;
      final held = _HeldDeparture.field(key: entry.key, card: card);
      held.linkIndex = _matchLink(
        chain,
        controller: card.controller,
        zone: card.zone,
        sequence: card.sequence,
        handSequence: null,
        code: card.code,
        chainWasEmpty: chainWasEmpty,
      );
      if (held.linkIndex != null) held.chainNumber = held.linkIndex! + 1;
      held.destination = _detectDestination(
        prev,
        board,
        controller: card.controller,
        code: card.code,
      );
      _attachMove(held, moveEvent);
      _held.add(held);
      changed = true;
    }
    // 手牌减少：被移除的那张先留在展示手牌里。
    _captureHandDepartures(
      prev.selfHand,
      board.selfHand,
      chain,
      _authBoard.myController,
      moveEvent,
      chainWasEmpty,
      (h) {
        h.destination = _detectDestination(
          prev,
          board,
          controller: h.controller,
          code: h.code,
        );
        _held.add(h);
        changed = true;
      },
    );
    _captureHandDepartures(
      prev.opponentHand,
      board.opponentHand,
      chain,
      1 - _authBoard.myController,
      moveEvent,
      chainWasEmpty,
      (h) {
        h.destination = _detectDestination(
          prev,
          board,
          controller: h.controller,
          code: h.code,
        );
        _held.add(h);
        changed = true;
      },
    );
    return changed;
  }

  /// 结算期暂存：本轮连锁内新出现、又在连锁结束前离场的场上卡。
  bool _captureResolutionDepartures(
    DuelBoardState prev,
    DuelBoardState board,
    DuelChainState chain,
    CardMoveEvent? moveEvent,
  ) {
    var changed = false;
    for (final entry in prev.fieldCards.entries) {
      final card = entry.value;
      if (!_isFieldZone(card.zone)) continue;
      if (!_chainAppearedKeys.contains(entry.key)) continue;
      final now = board.fieldCards[entry.key];
      if (now != null && now.code == card.code) continue;
      if (_held.any((h) => !h.isHand && h.fieldKey == entry.key)) continue;
      final held = _HeldDeparture.field(key: entry.key, card: card)
        ..holdForChain = true;
      held.destination = _detectDestination(
        prev,
        board,
        controller: card.controller,
        code: card.code,
      );
      _attachMove(held, moveEvent);
      _held.add(held);
      changed = true;
    }
    return changed;
  }

  void _captureHandDepartures(
    List<int> before,
    List<int> after,
    DuelChainState chain,
    int controller,
    CardMoveEvent? moveEvent,
    bool chainWasEmpty,
    void Function(_HeldDeparture) onCaptured,
  ) {
    final need = before.length - after.length;
    if (need <= 0) return;
    final chosen = <int>{};
    final linkForSeq = <int, int>{};
    // MSG_MOVE 给出的离手位置优先于发动卡的位置：手牌效果可能丢弃
    // 另一张卡作代价，发动卡本身仍在手中，不能将它重复插回展示手牌。
    if (moveEvent != null &&
        moveEvent.fromController == controller &&
        moveEvent.fromLocation == CARD_ZONE_HAND) {
      final seq = moveEvent.fromSequence;
      if (seq >= 0 &&
          seq < before.length &&
          (before[seq] <= 0 ||
              moveEvent.code <= 0 ||
              before[seq] == moveEvent.code)) {
        chosen.add(seq);
      }
    }
    // 对方手牌全是 0 占位（隐私）、己方也可能有同码复数张，单纯靠
    // 双指针 diff 只能得出「末尾少了一张」（如 [0,0,0,0,0]→[0,0,0,0]
    // 永远判成下标 4 被移除），而真正发动的那张在链环 location.sequence
    // 上（例如下标 1）。下标错了 → 暂存插回错位置，链环 BAN 标记查不到
    // 这张卡，卡也会提前离开手上，看不到「效果被无效」动画。
    // 无明确移动事件时，才用链上未结算的手牌环定位，不足再 diff 兜底。
    for (var li = 0; li < chain.chains.length; li++) {
      if (chosen.length >= need) break;
      final link = chain.chains[li];
      if (link.solved || link.failure != null) continue;
      if (link.controller != controller) continue;
      if (link.zone != CARD_ZONE_HAND) continue;
      final seq = link.sequence;
      if (seq < 0 || seq >= before.length) continue;
      if (chosen.contains(seq)) continue;
      if (_held.any(
        (h) => h.isHand && h.controller == controller && h.handSeq == seq,
      )) {
        continue;
      }
      // 明牌手牌时核对卡号，避免把更早的、已不在手上的旧环算进来。
      final codeAt = before[seq];
      if (codeAt > 0 && link.code > 0 && codeAt != link.code) continue;
      // 明牌数量未减少，说明该发动卡还在手上；真正离手的是其他代价卡。
      if (codeAt > 0 &&
          after.where((code) => code == codeAt).length >=
              before.where((code) => code == codeAt).length) {
        continue;
      }
      chosen.add(seq);
      linkForSeq[seq] = li;
      if (chosen.length >= need) break;
    }
    if (chosen.length < need) {
      // 顺序保持下的移除项：双指针找出没被匹配到的旧下标（跳过已选）。
      var j = 0;
      for (var i = 0; i < before.length && chosen.length < need; i++) {
        if (chosen.contains(i)) continue;
        if (j < after.length && before[i] == after[j]) {
          j++;
          continue;
        }
        if (_held.any(
          (h) => h.isHand && h.controller == controller && h.handSeq == i,
        )) {
          continue;
        }
        chosen.add(i);
      }
    }
    final ordered = chosen.toList()..sort();
    for (final i in ordered) {
      final held = _HeldDeparture.hand(
        controller: controller,
        sequence: i,
        code: before[i],
      );
      held.linkIndex =
          linkForSeq[i] ??
          _matchLink(
            chain,
            controller: controller,
            zone: CARD_ZONE_HAND,
            sequence: i,
            handSequence: i,
            code: before[i],
            chainWasEmpty: chainWasEmpty,
          );
      if (held.linkIndex != null) held.chainNumber = held.linkIndex! + 1;
      _attachMove(held, moveEvent);
      onCaptured(held);
    }
  }

  int? _matchLink(
    DuelChainState chain, {
    required int controller,
    required int zone,
    required int sequence,
    required int? handSequence,
    required int code,
    required bool chainWasEmpty,
  }) {
    // 只匹配本轮新入链的环：chainWasEmpty 说明刚收到第一条 CHAINING，
    // 此时唯一的未结算环就是它；否则按 controller/位置/卡号精确匹配。
    int? fallback;
    for (var i = 0; i < chain.chains.length; i++) {
      final link = chain.chains[i];
      if (link.solved || link.failure != null) continue;
      if (link.controller != controller) continue;
      var lz = link.zone;
      var ls = link.sequence;
      if ((lz & CARD_ZONE_FZONE) != 0) {
        lz = CARD_ZONE_SZONE;
        ls = 5;
      }
      var oz = zone;
      var os = sequence;
      if ((oz & CARD_ZONE_FZONE) != 0) {
        oz = CARD_ZONE_SZONE;
        os = 5;
      }
      if (handSequence != null) {
        if (lz != CARD_ZONE_HAND) continue;
        if (ls != sequence) continue;
      } else {
        if ((lz & (CARD_ZONE_MZONE | CARD_ZONE_SZONE)) == 0) continue;
        if (oz != lz || os != ls) continue;
      }
      if (link.code == code) return i;
      if (code <= 0 && fallback == null) fallback = i;
    }
    if (fallback != null) return fallback;
    // 手牌可按位置精确匹配，不把首环的其他弃牌代价误认成发动卡本身。
    if (handSequence == null && chainWasEmpty && chain.chains.length == 1) {
      final only = chain.chains.first;
      if (only.controller == controller &&
          !only.solved &&
          only.failure == null) {
        return 0;
      }
    }
    return null;
  }

  ({int controller, int zone})? _detectDestination(
    DuelBoardState prev,
    DuelBoardState next, {
    required int controller,
    required int code,
  }) {
    final my = next.myController;
    final isSelf = controller == my;
    if ((isSelf ? next.selfGrave : next.oppGrave) >
        (isSelf ? prev.selfGrave : prev.oppGrave)) {
      return (controller: controller, zone: CARD_ZONE_GRAVE);
    }
    if ((isSelf ? next.selfRemoved : next.oppRemoved) >
        (isSelf ? prev.selfRemoved : prev.oppRemoved)) {
      return (controller: controller, zone: CARD_ZONE_REMOVED);
    }
    if ((isSelf ? next.selfExtra : next.oppExtra) >
        (isSelf ? prev.selfExtra : prev.oppExtra)) {
      return (controller: controller, zone: CARD_ZONE_EXTRA);
    }
    if ((isSelf ? next.selfDeck : next.oppDeck) >
        (isSelf ? prev.selfDeck : prev.oppDeck)) {
      return (controller: controller, zone: CARD_ZONE_DECK);
    }
    return null;
  }

  void _attachMove(_HeldDeparture held, CardMoveEvent? moveEvent) {
    if (moveEvent == null || held.moveEvent != null) return;
    if (held.code > 0 && moveEvent.code > 0 && moveEvent.code != held.code) {
      return;
    }
    if (held.isHand) {
      if (moveEvent.fromLocation != CARD_ZONE_HAND) return;
      if (moveEvent.fromController != held.controller) return;
      if (moveEvent.fromSequence != held.handSeq) return;
    } else {
      var fromLoc = moveEvent.fromLocation;
      var fromSeq = moveEvent.fromSequence;
      if ((fromLoc & CARD_ZONE_FZONE) != 0) {
        fromLoc = CARD_ZONE_SZONE;
        fromSeq = 5;
      }
      var oz = held.originZone;
      var os = held.sequence;
      if ((oz & CARD_ZONE_FZONE) != 0) {
        oz = CARD_ZONE_SZONE;
        os = 5;
      }
      if (moveEvent.fromController != held.controller) return;
      if (fromLoc != oz || fromSeq != os) return;
    }
    held.moveEvent = moveEvent;
    _deferredMoveIds.add(moveEvent.id);
  }

  void _refreshReleases(bool chainEnded) {
    if (_held.isEmpty) return;
    for (final held in _held) {
      if (held.releasing) continue;
      if (held.holdForChain) {
        // 本轮连锁内「刚登场又马上离场」的卡：等整条连锁结束再走。
        if (chainEnded) {
          held.releasing = true;
          held.releaseIn = _failureOfHeld(held) != null ? 0 : endLinger;
        }
        continue;
      }
      final linkIndex = held.linkIndex;
      if (linkIndex != null) held.chainNumber ??= linkIndex + 1;
      if (!chainEnded &&
          linkIndex != null &&
          linkIndex < _chain.chains.length) {
        final link = _chain.chains[linkIndex];
        final failure = link.failure;
        if (failure != null) {
          held.failedLink = link;
          held.releasing = true;
          held.releaseIn = 0;
        } else if (link.solved) {
          held.releasing = true;
          held.releaseIn = 0;
        }
        continue;
      }
      if (linkIndex != null) {
        // 链已清空/下标越界：按 sticky 失败或直接放行。
        final failure = _failureOfHeld(held);
        held.releasing = true;
        held.releaseIn = failure != null ? 0 : endLinger;
        continue;
      }
      // 非环代价卡：等进入结算（或连锁结束）再放行。
      if (chainEnded || _chain.chainSealed) {
        held.releasing = true;
        held.releaseIn = costLinger;
      }
    }
  }

  ChainFailure? _stickyFailureFor(_HeldDeparture held) {
    if (held.isHand) {
      return _handFailures[(held.controller, held.handSeq!)]?.failure;
    }
    return _fieldFailures[held.fieldKey!]?.failure;
  }

  ChainFailure? _failureOfHeld(_HeldDeparture held) =>
      held.failedLink?.failure ?? _stickyFailureFor(held);

  /// 推进计时；返回补播事件与展示/失败标记是否变化。
  ChainStageTick tick(double dt) {
    if (dt <= 0) return const ChainStageTick();
    var failureChanged = false;
    _now += dt;
    _releasedFieldMarks.clear();

    final expiredField = _fieldFailures.entries
        .where((e) => e.value.expireAt <= _now)
        .map((e) => e.key)
        .toList();
    for (final key in expiredField) {
      _fieldFailures.remove(key);
      failureChanged = true;
    }
    final expiredHand = _handFailures.entries
        .where((e) => e.value.expireAt <= _now)
        .map((e) => e.key)
        .toList();
    for (final key in expiredHand) {
      _handFailures.remove(key);
      failureChanged = true;
    }
    _recentSolvedLinks.removeWhere((_, value) => value.expireAt <= _now);

    var released = false;
    for (var i = _held.length - 1; i >= 0; i--) {
      final held = _held[i];
      held.heldTime += dt;
      if (!held.releasing && held.heldTime >= maxHoldSeconds) {
        held.releasing = true;
        held.releaseIn = endLinger;
      }
      final releaseIn = held.releaseIn;
      if (held.releasing && releaseIn != null) {
        held.releaseIn = releaseIn - dt;
        if (held.releaseIn! <= 0) {
          final failure = _failureOfHeld(held);
          final sequence = held.chainNumber ?? (held.linkIndex != null
              ? held.linkIndex! + 1
              : null);
          failureChanged |= _clearDepartureFailure(
            held.controller,
            held.originZone,
            held.sequence,
          );
          final event = held.moveEvent;
          if (event != null) {
            _releasedMoves.add(event);
            final mark = ChainMoveMark(
              failure: failure,
              sequence: sequence,
              destroyed:
                  failure != null &&
                  event.isDestroyed &&
                  !event.isBattleDestroyed,
            );
            if (!mark.isEmpty) {
              _releasedMarks[event.id] = mark;
              final fieldKey = held.fieldKey;
              if (fieldKey != null && _isFieldZone(held.originZone)) {
                _releasedFieldMarks[fieldKey] = mark;
              }
            }
          }
          _held.removeAt(i);
          released = true;
        }
      }
    }
    var displayChanged = false;
    if (released) displayChanged = _recomputeDisplay();
    return ChainStageTick(
      displayChanged: displayChanged,
      failureChanged: failureChanged,
    );
  }

  List<CardMoveEvent> takeReleasedMoves() {
    final moves = List<CardMoveEvent>.from(_releasedMoves);
    _releasedMoves.clear();
    return moves;
  }

  /// 重建展示棋盘；返回是否与旧展示棋盘不同。
  bool _recomputeDisplay() {
    final auth = _authBoard;
    final my = auth.myController;
    if (_held.isEmpty) {
      final changed = !identical(displayBoard, auth);
      displayBoard = auth;
      return changed;
    }
    final fields = Map<String, FieldCard>.of(auth.fieldCards);
    var selfGraveCodes = List<int>.of(auth.selfGraveCodes);
    var oppGraveCodes = List<int>.of(auth.opponentGraveCodes);
    var selfRemovedCodes = List<int>.of(auth.selfRemovedCodes);
    var oppRemovedCodes = List<int>.of(auth.opponentRemovedCodes);
    var selfExtraCodes = List<int>.of(auth.selfExtraCodes);
    var oppExtraCodes = List<int>.of(auth.opponentExtraCodes);
    var selfDeck = auth.selfDeck;
    var oppDeck = auth.oppDeck;
    var selfExtra = auth.selfExtra;
    var oppExtra = auth.oppExtra;
    var selfGrave = auth.selfGrave;
    var oppGrave = auth.oppGrave;
    var selfRemoved = auth.selfRemoved;
    var oppRemoved = auth.oppRemoved;

    final selfHandCodes = List<int>.of(auth.selfHand);
    final oppHandCodes = List<int>.of(auth.opponentHand);
    final selfInserts = <(int, int)>[];
    final oppInserts = <(int, int)>[];
    for (final held in _held) {
      if (_isPileZone(held.originZone)) {
        final self = held.controller == my;
        void restore(List<int> codes) =>
            codes.insert(held.sequence.clamp(0, codes.length), held.code);
        switch (held.originZone) {
          case CARD_ZONE_GRAVE:
            if (self) {
              selfGrave++;
              restore(selfGraveCodes);
            } else {
              oppGrave++;
              restore(oppGraveCodes);
            }
          case CARD_ZONE_REMOVED:
            if (self) {
              selfRemoved++;
              restore(selfRemovedCodes);
            } else {
              oppRemoved++;
              restore(oppRemovedCodes);
            }
          case CARD_ZONE_EXTRA:
            if (self) {
              selfExtra++;
              restore(selfExtraCodes);
            } else {
              oppExtra++;
              restore(oppExtraCodes);
            }
          case CARD_ZONE_DECK:
            if (self) {
              selfDeck++;
            } else {
              oppDeck++;
            }
        }
      } else if (!held.isHand) {
        final key = held.fieldKey!;
        if (!fields.containsKey(key)) fields[key] = held.fieldCard!;
      } else if (held.controller == my) {
        selfInserts.add((held.handSeq!, held.code));
      } else {
        oppInserts.add((held.handSeq!, held.code));
      }
      final dest = held.destination;
      if (dest != null) {
        final isSelf = dest.controller == my;
        final move = held.moveEvent;
        if (move != null && _isFieldZone(dest.zone)) {
          final (c, z, i) = _location(
            dest.controller,
            dest.zone,
            move.toSequence,
          );
          final key = zoneKeyOf(c, z, i);
          if (fields[key]?.code == move.code || move.code == 0) {
            fields.remove(key);
          }
        }
        switch (dest.zone) {
          case CARD_ZONE_HAND:
            final hand = isSelf ? selfHandCodes : oppHandCodes;
            final i = move?.toSequence;
            if (i != null && i >= 0 && i < hand.length) hand.removeAt(i);
          case CARD_ZONE_GRAVE:
            if (isSelf) {
              if (selfGrave > 0) selfGrave--;
              _removeOne(selfGraveCodes, held.code);
            } else {
              if (oppGrave > 0) oppGrave--;
              _removeOne(oppGraveCodes, held.code);
            }
            break;
          case CARD_ZONE_REMOVED:
            if (isSelf) {
              if (selfRemoved > 0) selfRemoved--;
              _removeOne(selfRemovedCodes, held.code);
            } else {
              if (oppRemoved > 0) oppRemoved--;
              _removeOne(oppRemovedCodes, held.code);
            }
            break;
          case CARD_ZONE_EXTRA:
            if (isSelf) {
              if (selfExtra > 0) selfExtra--;
              _removeOne(selfExtraCodes, held.code);
            } else {
              if (oppExtra > 0) oppExtra--;
              _removeOne(oppExtraCodes, held.code);
            }
            break;
          case CARD_ZONE_DECK:
            if (isSelf) {
              if (selfDeck > 0) selfDeck--;
            } else {
              if (oppDeck > 0) oppDeck--;
            }
            break;
        }
      }
    }
    final selfHand = _mergedHand(selfHandCodes, selfInserts);
    final oppHand = _mergedHand(oppHandCodes, oppInserts);
    final next = auth.copyWith(
      fieldCards: fields,
      selfHand: selfHand,
      opponentHand: oppHand,
      selfGraveCodes: selfGraveCodes,
      opponentGraveCodes: oppGraveCodes,
      selfRemovedCodes: selfRemovedCodes,
      opponentRemovedCodes: oppRemovedCodes,
      selfExtraCodes: selfExtraCodes,
      opponentExtraCodes: oppExtraCodes,
      selfDeck: selfDeck,
      oppDeck: oppDeck,
      selfExtra: selfExtra,
      oppExtra: oppExtra,
      selfGrave: selfGrave,
      oppGrave: oppGrave,
      selfRemoved: selfRemoved,
      oppRemoved: oppRemoved,
    );
    final changed = displayBoard != next;
    displayBoard = next;
    return changed;
  }

  /// 把暂存的手牌按原下标插回权威手牌列表（顺序稳定，占用则顺延/回退）。
  List<int> _mergedHand(List<int> auth, List<(int, int)> inserts) {
    if (inserts.isEmpty) return List<int>.of(auth);
    final total = auth.length + inserts.length;
    final slots = List<int?>.filled(total, null);
    final sorted = [...inserts]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (seq, code) in sorted) {
      var idx = seq.clamp(0, total - 1);
      while (idx < total && slots[idx] != null) {
        idx++;
      }
      if (idx >= total) {
        idx = total - 1;
        while (idx >= 0 && slots[idx] != null) {
          idx--;
        }
      }
      if (idx >= 0) slots[idx] = code;
    }
    var ai = 0;
    for (var i = 0; i < total; i++) {
      if (slots[i] == null && ai < auth.length) slots[i] = auth[ai++];
    }
    final out = <int>[];
    for (final v in slots) {
      if (v != null) out.add(v);
    }
    while (ai < auth.length) {
      out.add(auth[ai++]);
    }
    return out;
  }

  /// 手牌下标映射：权威快照下标 → 展示快照下标（暂存插回会让后面的卡右移）。
  int displayHandIndex(int controller, int authIndex) {
    final isSelf = controller == _authBoard.myController;
    final auth = isSelf ? _authBoard.selfHand : _authBoard.opponentHand;
    if (authIndex < 0 || authIndex >= auth.length) return authIndex;
    final inserts = <(int, int)>[
      for (final h in _held)
        if (h.isHand && h.controller == controller) (h.handSeq!, h.code),
    ];
    if (inserts.isEmpty) return authIndex;
    // 用互不相同的负 token 代替暂存卡，重建合并顺序后数第 authIndex 张的位置。
    final total = auth.length + inserts.length;
    final slots = List<int?>.filled(total, null);
    final sorted = [...inserts]..sort((a, b) => a.$1.compareTo(b.$1));
    var token = -1;
    for (final (seq, _) in sorted) {
      var idx = seq.clamp(0, total - 1);
      while (idx < total && slots[idx] != null) {
        idx++;
      }
      if (idx >= total) {
        idx = total - 1;
        while (idx >= 0 && slots[idx] != null) {
          idx--;
        }
      }
      if (idx >= 0) slots[idx] = token--;
    }
    var ai = 0;
    for (var i = 0; i < total; i++) {
      final v = slots[i];
      if (v == null) {
        if (ai < auth.length) {
          if (ai == authIndex) return i;
          ai++;
        }
      }
    }
    return authIndex;
  }

  static void _removeOne(List<int> list, int code) {
    if (list.isEmpty) return;
    for (var i = list.length - 1; i >= 0; i--) {
      final v = list[i];
      if (v == code || v == 0 || code == 0) {
        list.removeAt(i);
        return;
      }
    }
  }

  static bool _isFieldZone(int zone) =>
      (zone & (CARD_ZONE_MZONE | CARD_ZONE_SZONE | CARD_ZONE_FZONE)) != 0;

  /// 卡组/额外/墓地/除外：整堆共用一个显示目标与失败标记。
  static bool _isPileZone(int zone) =>
      zone == CARD_ZONE_DECK ||
      zone == CARD_ZONE_GRAVE ||
      zone == CARD_ZONE_REMOVED ||
      zone == CARD_ZONE_EXTRA;
}

/// 一次放行离场移动携带的连锁标记：失败 BAN + 连锁序号。
///
/// 表现层在移动/离场途中保留，落地销毁展示组件即隐藏。
class ChainMoveMark {
  const ChainMoveMark({
    this.failure,
    this.sequence,
    this.destroyed = false,
  });
  final ChainFailure? failure;
  final int? sequence;

  /// 被无效的卡本次离场是否由破坏导致；表现层据此改用破坏覆盖样式。
  final bool destroyed;
  bool get isEmpty => failure == null && sequence == null;
}

class _RecentSolvedLink {
  _RecentSolvedLink({
    required this.code,
    required this.chainNumber,
    required this.expireAt,
  });
  final int code;
  final int chainNumber;
  final double expireAt;
}

class _StickyFailure {
  _StickyFailure(this.failure, this.expireAt, this.sequence, this.chainNumber);
  final int sequence;
  final ChainFailure failure;
  final double expireAt;

  /// 记下失败时所在的连锁序号（1-based），链清空后仍能带进离场动画。
  final int? chainNumber;
}

class _HeldDeparture {
  _HeldDeparture.field({required String key, required FieldCard card})
    : isHand = false,
      fieldKey = key,
      fieldCard = card,
      handSeq = null,
      code = card.code,
      controller = card.controller,
      originZone = card.zone,
      sequence = card.sequence;

  _HeldDeparture.hand({
    required this.controller,
    required int sequence,
    required this.code,
  }) : isHand = true,
       fieldKey = null,
       fieldCard = null,
       originZone = CARD_ZONE_HAND,
       sequence = sequence,
       handSeq = sequence;

  _HeldDeparture.pile({
    required this.controller,
    required this.originZone,
    required this.sequence,
    required this.fieldKey,
    required this.code,
  }) : isHand = false,
       fieldCard = null,
       handSeq = null;

  final bool isHand;
  final String? fieldKey;
  final FieldCard? fieldCard;
  final int? handSeq;
  final int code;
  final int controller;
  final int originZone;
  final int sequence;

  int? linkIndex;
  int? chainNumber;
  ChainLink? failedLink;
  bool holdForChain = false;
  CardMoveEvent? moveEvent;
  ({int controller, int zone})? destination;
  double heldTime = 0;
  bool releasing = false;
  double? releaseIn;
}

class ChainStageUpdate {
  const ChainStageUpdate({
    this.displayChanged = false,
    this.failureChanged = false,
  });
  final bool displayChanged;
  final bool failureChanged;
}

class ChainStageTick {
  const ChainStageTick({
    this.displayChanged = false,
    this.failureChanged = false,
  });
  final bool displayChanged;
  final bool failureChanged;
}
