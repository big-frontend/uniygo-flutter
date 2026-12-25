import 'duel_card_info_provider.dart';
import 'dart:async';

import 'package:applog/console.dart' as console;

import 'package:biz/service_providers.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:resource_data/card_info.dart' as pkg;

import '../states/duel_board_state.dart';
import '../states/field_card.dart';
import '../../util/field_zone_key.dart';
import '../room/duel_room_provider.dart' show duelRoomProvider;
import '../states/duel_field_helpers.dart';
import 'duel_log_provider.dart';

part 'duel_board_provider.g.dart';

// ──────────────────────────────────────────
// Notifier：只写 DuelBoardState
// ──────────────────────────────────────────

/// 场地事实的 Notifier：MSG_* 中「牌在哪、还剩几张、牌怎么动」的写逻辑。
///
/// 拆分自原 `DuelFieldNotifier`：跨 provider 的复合消息由
/// `DuelMessageRouter` 编排；场地卡派生出的召唤、抽卡、战斗、洗切与
/// 昵称表现事件也统一归本类，本类不写 LP / 阶段。
/// 卡信息缓存与战报（duelLogs）也归本类——两者都只落 board 字段，
/// 且被其它子 notifier 以「调用」方式复用（不是共享写入）。
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelBoardNotifier extends _$DuelBoardNotifier {
  /// 卡信息加载/缓存另立 provider：本类只把回填结果写回场地。
  DuelCardInfoNotifier get _cardInfo => ref.read(duelCardInfoProvider.notifier);
  bool _disposed = false;
  Timer? _battlePresentationTimer;

  /// 目标环/取对象连线是**瞬时**反馈：协议只在建立时下发 MSG_BECOME_TARGET /
  /// MSG_CARD_TARGET，效果处理完/对象转移后并不保证有 MSG_CANCEL_TARGET，
  /// 不清就会一直挂在场上（实机：「几个红框一直不消失」）。2.4 秒后自动
  /// 清掉瞬时关系；装备连线（MSG_EQUIP，持续事实）保留，由离场 prune 回收。
  Timer? _relationTimer;
  static const relationFeedbackHold = Duration(milliseconds: 2400);

  @override
  DuelBoardState build() {
    // 同步房间对战模式（tag 判定影响座位↔引擎玩家映射，见 playerNameOf）。
    // 用 read 取初值 + listen 跟变化，而不用 watch：watch 会在房间状态
    // 任意变更时重建本 notifier，把整个战场状态清空。
    final roomMode = ref.read(
      duelRoomProvider.select((s) => s.roomOptions?.mode),
    );
    ref.listen(duelRoomProvider.select((s) => s.roomOptions?.mode), (
      prev,
      next,
    ) {
      if (next != null && next != state.roomMode) {
        state = state.copyWith(roomMode: next);
      }
    });
    // 同步我方座位号（引擎编号 ↔ 座位映射的锚点，见 teamOfEnginePlayer）。
    // selfType 由大厅阶段的 STOC_TYPE_CHANGE 给出，整场对局期间不再变化。
    final selfType = ref.read(duelRoomProvider.select((s) => s.selfType));
    ref.listen(duelRoomProvider.select((s) => s.selfType), (prev, next) {
      final seat = next.isDuelist ? next.slot : -1;
      if (seat != state.mySeat) {
        state = state.copyWith(mySeat: seat);
      }
    });
    ref.onDispose(() {
      _disposed = true;
      _battlePresentationTimer?.cancel();
      _battlePresentationTimer = null;
      _relationTimer?.cancel();
      _relationTimer = null;
    });
    return DuelBoardState(
      roomMode: roomMode,
      mySeat: selfType.isDuelist ? selfType.slot : -1,
    );
  }

  // ──────────────────────────────────────────
  // 卡信息回填（加载与缓存版本见 DuelCardInfoNotifier）
  // ──────────────────────────────────────────

  /// 用卡查库（CardInfo）基础攻守兜底场上怪兽缺失的攻守值。
  ///
  /// 协议现实：服务器并不为每张场上怪兽推送完整数据——MZONE 整区快照
  /// 只带 code+position（flag=0x3），MSG_UPDATE_CARD 全量数据是
  /// CTOS_UPDATE_CARD 查询的回包（本客户端不发该查询），攻守值仅在
  /// 数值变化/战斗结算（MSG_BATTLE）时广播。因此「对方刚召唤、未战斗
  /// 未变更」的怪兽 attack/defense 恒为 null，场地徽章只显示
  /// "ATK"/"DEF" 字样没有数值（官方客户端此处读本地 cards.cdb 基础值）。
  ///
  /// 这里在卡信息入库后按 code 回退基础攻守：仅补 null 字段，
  /// 服务器之后推送的当前值仍优先（_applyUpdateAction 的 ?? 链），
  /// 不改变「服务器值 = 当前值」的语义优先级。负值（? 怪）不兜底。
  void backfillBattleStats(pkg.CardInfo info) {
    if (_disposed) return;
    final isXyz = info.isXyz;
    final isLink = info.isLink;
    // CardInfo.level 对 XYZ 存负的阶级值；连接怪兽存连接值；其余为等级。
    final infoRank = isXyz && info.level != 0 ? info.level.abs() : null;
    final infoLink = isLink && info.level > 0 ? info.level : null;
    final infoLevel = !isXyz && !isLink && info.level > 0 ? info.level : null;
    Map<String, FieldCard>? patched;
    for (final entry in state.fieldCards.entries) {
      final card = entry.value;
      if (card.code != info.code || card.zone != CARD_ZONE_MZONE) continue;
      final fillAttack = card.attack == null && info.attack >= 0;
      final fillDefense = card.defense == null && info.defense >= 0;
      // 基础攻守始终兜底：之后协议下发修正值后，展示层才能与基准对比。
      final fillBaseAttack = card.baseAttack == null && info.attack >= 0;
      final fillBaseDefense = card.baseDefense == null && info.defense >= 0;
      final fillLevel =
          infoLevel != null && (card.level == null || card.level! <= 0);
      final fillRank = infoRank != null && (card.rank == null || card.rank! <= 0);
      final fillLink = infoLink != null && (card.link == null || card.link! <= 0);
      final fillLscale =
          info.lscale > 0 && (card.lscale == null || card.lscale! <= 0);
      final fillRscale =
          info.rscale > 0 && (card.rscale == null || card.rscale! <= 0);
      if (!fillAttack &&
          !fillDefense &&
          !fillBaseAttack &&
          !fillBaseDefense &&
          !fillLevel &&
          !fillRank &&
          !fillLink &&
          !fillLscale &&
          !fillRscale) {
        continue;
      }
      patched ??= Map<String, FieldCard>.from(state.fieldCards);
      patched[entry.key] = card.copyWith(
        attack: fillAttack ? info.attack : null,
        defense: fillDefense ? info.defense : null,
        baseAttack: fillBaseAttack ? info.attack : null,
        baseDefense: fillBaseDefense ? info.defense : null,
        level: fillLevel ? infoLevel : card.level,
        rank: fillRank ? infoRank : null,
        link: fillLink ? infoLink : null,
        lscale: fillLscale ? info.lscale : null,
        rscale: fillRscale ? info.rscale : null,
      );
    }
    if (patched != null) {
      state = state.copyWith(fieldCards: patched);
    }
  }

  // ──────────────────────────────────────────
  // 战场消息应用
  // ──────────────────────────────────────────

  /// 场上卡显示名：FieldCard.name 未回填（卡信息尚未异步入库）时
  /// 同步查缓存兜底，均无则「怪兽」。
  String fieldCardName(String zoneKey) {
    final card = state.fieldCards[zoneKey];
    return card?.name ?? _cardInfo.getCardInfo(card?.code ?? 0)?.name ?? '怪兽';
  }

  /// MSG_START 的 board 部分：身份、卡组数量、手牌、场地与场地表现事件清空。
  ///
  /// LP/回合/胜负属 status，连锁栈属 chain，由编排层分别写入。
  void applyStart(MsgStart msg) {
    _cancelRelationExpiry();
    // MSG_START 首字节是服务端按客户端单独下发的引擎玩家编号
    // （0x00 = 引擎 0 号玩家，0x01 = 引擎 1 号玩家），不是房间座位号。
    final isPlayer0 = msg.isPlayer0;
    state = state.copyWith(
      myController: isPlayer0 ? 0 : 1,
      selfDeck: isPlayer0 ? msg.deckSize1 : msg.deckSize2,
      selfExtra: isPlayer0 ? msg.extraSize1 : msg.extraSize2,
      oppDeck: isPlayer0 ? msg.deckSize2 : msg.deckSize1,
      oppExtra: isPlayer0 ? msg.extraSize2 : msg.extraSize1,
      selfHand: const [],
      opponentHand: const [],
      fieldCards: const {},
      cardMoveEvent: null,
      drawAnimationEvent: null,
      drawAnimationTick: 0,
      battlePresentation: null,
      lastAttackFrom: null,
      lastAttackTo: null,
      effectTargetKeys: const {},
      cardLinks: const {},
      relationEvent: null,
      relationTick: 0,
    );
  }

  /// 新对局清理：清空上一局残留的抽卡动画、战斗演出与攻击残留。
  void clearForNewDuel() {
    _cancelRelationExpiry();
    state = state.copyWith(
      drawAnimationEvent: null,
      drawAnimationTick: 0,
      battlePresentation: null,
      lastAttackFrom: null,
      lastAttackTo: null,
      effectTargetKeys: const {},
      cardLinks: const {},
      relationEvent: null,
      relationTick: 0,
    );
  }

  /// 处理抽卡消息，并同步手牌与卡组剩余数量。
  ///
  /// 对方手牌隐私：对方抽到的卡只记数量（存 0 占位），
  /// 不落地明文卡密；UI 对方手牌只渲染卡背（cardsVisible: false）。
  ///
  /// 返回值是本次抽卡动画要展示的卡密（对方抽卡为 0 占位），
  /// 由编排层交给 [emitDrawAnimation] 发事件。
  List<int> applyDraw(MsgDraw msg) {
    final isMyDraw = msg.player == state.myController;
    final drawnCodes = isMyDraw
        ? List<int>.of(msg.cards)
        : List<int>.filled(msg.cards.length, 0);
    if (isMyDraw) {
      state = state.copyWith(
        selfHand: [...state.selfHand, ...msg.cards],
        selfDeck: state.selfDeck - msg.count,
      );
    } else {
      state = state.copyWith(
        opponentHand: [...state.opponentHand, ...drawnCodes],
        oppDeck: state.oppDeck - msg.count,
      );
    }
    return drawnCodes;
  }

  /// 批量应用服务端发来的区域更新。
  void applyUpdateData(MsgUpdateData msg) {
    // 怪兽区的 MSG_UPDATE_DATA 是「7 槽位整区快照」：先清空该玩家怪兽区，
    // 再按快照重建。**整区重建必须一次提交**——若先 state = 清空再逐张写回，
    // 监听者（3D 立牌）会看到「整区为空」的中间帧：这一排怪先被拆掉、下一帧
    // 再重新生成，实机就是「召唤 / 发动效果时整排卡不停闪一下」。
    if (msg.zone == CARD_ZONE_MZONE) {
      _applyFieldZoneSnapshot(msg);
      return;
    }
    for (final action in msg.actions) {
      final location = action.location;
      if (location == null) continue;
      _applyUpdateAction(
        controller: location.controller,
        zone: location.location,
        sequence: location.sequence,
        position: location.position,
        // 里侧卡（对端）可能不带 CODE flag（code==null）：用 0 兜底，
        // 仍占槽并渲染卡背，而不是当作空槽跳过。
        code: action.code ?? 0,
        action: action,
      );
    }
  }

  /// 怪兽区整区快照：清空 + 重建，**只提交一次**。
  ///
  /// 快照只带 code/position（不含 attack/defense/name），清空重建会丢掉
  /// 之前从 MSG_UPDATE_CARD / MSG_BATTLE 拿到的攻守与卡名；这里先按 key
  /// 备份旧怪兽区卡，重建时回退这些字段，避免攻击力徽章消失。
  void _applyFieldZoneSnapshot(MsgUpdateData msg) {
    final prevZoneCards = <String, FieldCard>{
      for (final e in state.fieldCards.entries)
        if (e.value.controller == msg.player && e.value.zone == CARD_ZONE_MZONE)
          e.key: e.value,
    };
    // 以「去掉该玩家怪兽区」的卡表为底，按快照写回；全程不中途赋值。
    final cards = Map<String, FieldCard>.of(
      _clearZone(state, msg.player, CARD_ZONE_MZONE).fieldCards,
    );
    var atkFallbackCount = 0;
    for (final action in msg.actions) {
      final location = action.location;
      if (location == null) continue;
      final key = state.fieldCardKey(
        location.controller,
        location.location,
        location.sequence,
      );
      final fallback = prevZoneCards[key];
      if (fallback != null &&
          action.attack == null &&
          fallback.attack != null) {
        atkFallbackCount++;
      }
      cards[key] = _fieldCardFromAction(
        controller: location.controller,
        zone: location.location,
        sequence: location.sequence,
        position: location.position,
        code: action.code ?? 0,
        action: action,
        previous: fallback,
      );
    }
    console.log(
      'applyUpdateData: MZONE rebuild player=${msg.player} '
      'prev=${prevZoneCards.length} actions=${msg.actions.length} '
      'atkFallback=${atkFallbackCount}',
    );
    state = state.copyWith(fieldCards: cards);
  }

  /// 清掉指定玩家在指定区域的全部场地卡（保留其它区域）。
  DuelBoardState _clearZone(DuelBoardState s, int controller, int zone) {
    final cards = <String, FieldCard>{};
    for (final entry in s.fieldCards.entries) {
      final card = entry.value;
      if (card.controller == controller && card.zone == zone) continue;
      cards[entry.key] = card;
    }
    return s.copyWith(fieldCards: cards);
  }

  /// 应用单张卡片的增量更新。
  void applyUpdateCard(MsgUpdateCard msg) {
    final action = msg.action;
    if (action == null) return;
    _applyUpdateAction(
      controller: msg.player,
      zone: msg.zone,
      sequence: msg.sequence,
      position: action.location?.position ?? 0,
      code: action.code ?? 0,
      action: action,
    );
  }

  /// 使用整包场面快照重建本地战场状态。
  ///
  /// LP 属于 status，这里只带回快照里出现的双方 LP（null = 该侧不在快照里，
  /// 保持 status 现有值），由编排层写入 status。
  ({int? selfLp, int? opponentLp}) applyReloadField(MsgReloadField msg) {
    final fieldCards = <String, FieldCard>{};
    final selfGraveCodes = <int>[];
    final opponentGraveCodes = <int>[];
    final selfRemovedCodes = <int>[];
    final opponentRemovedCodes = <int>[];
    final selfExtraCodes = <int>[];
    final opponentExtraCodes = <int>[];
    int? selfLp;
    int? opponentLp;
    var selfDeck = 0, selfExtra = 0, selfGrave = 0, selfRemoved = 0;
    var oppDeck = 0, oppExtra = 0, oppGrave = 0, oppRemoved = 0;
    var selfHand = const <int>[];
    var opponentHand = const <int>[];

    void seedPlaceholder(List<int> list, int sequence) {
      while (list.length <= sequence) {
        list.add(0);
      }
    }

    for (final playerState in msg.players) {
      final isSelf = playerState.player == state.myController;
      if (isSelf) {
        selfLp = playerState.lp;
      } else {
        opponentLp = playerState.lp;
      }

      int deck = 0, extra = 0, grave = 0, removed = 0, hand = 0;
      for (final action in playerState.zoneActions) {
        switch (action.zone) {
          case CARD_ZONE_DECK:
            deck++;
            break;
          case CARD_ZONE_EXTRA:
            extra++;
            if (isSelf) {
              while (selfExtraCodes.length <= action.sequence) {
                final index = selfExtraCodes.length;
                selfExtraCodes.add(
                  index < state.knownSelfExtraDeckCodes.length
                      ? state.knownSelfExtraDeckCodes[index]
                      : 0,
                );
              }
            } else {
              seedPlaceholder(opponentExtraCodes, action.sequence);
            }
            break;
          case CARD_ZONE_GRAVE:
            grave++;
            seedPlaceholder(
              isSelf ? selfGraveCodes : opponentGraveCodes,
              action.sequence,
            );
            break;
          case CARD_ZONE_REMOVED:
            removed++;
            seedPlaceholder(
              isSelf ? selfRemovedCodes : opponentRemovedCodes,
              action.sequence,
            );
            break;
          case CARD_ZONE_HAND:
            hand++;
            break;
          default:
            if (state.isOnFieldLocation(action.zone)) {
              final normalizedZone = DuelBoardState.normalizeZone(action.zone);
              final normalizedSequence = DuelBoardState.normalizeSequence(
                action.zone,
                action.sequence,
              );
              fieldCards[state.fieldCardKey(
                playerState.player,
                action.zone,
                action.sequence,
              )] = FieldCard(
                code: 0,
                controller: playerState.player,
                zone: normalizedZone,
                sequence: normalizedSequence,
                position: action.position ?? 0,
                overlayCount: action.overlayCount,
                disabled: false,
              );
            }
        }
      }

      if (isSelf) {
        selfDeck = deck;
        selfExtra = extra;
        selfGrave = grave;
        selfRemoved = removed;
        selfHand = List<int>.filled(hand, 0);
      } else {
        oppDeck = deck;
        oppExtra = extra;
        oppGrave = grave;
        oppRemoved = removed;
        opponentHand = List<int>.filled(hand, 0);
      }
    }

    state = state.copyWith(
      fieldCards: fieldCards,
      selfHand: selfHand,
      opponentHand: opponentHand,
      selfGraveCodes: selfGraveCodes,
      opponentGraveCodes: opponentGraveCodes,
      selfRemovedCodes: selfRemovedCodes,
      opponentRemovedCodes: opponentRemovedCodes,
      selfExtraCodes: selfExtraCodes,
      opponentExtraCodes: opponentExtraCodes,
      selfDeck: selfDeck,
      selfExtra: selfExtra,
      selfGrave: selfGrave,
      selfRemoved: selfRemoved,
      oppDeck: oppDeck,
      oppExtra: oppExtra,
      oppGrave: oppGrave,
      oppRemoved: oppRemoved,
    );
    state = _pruneRelations(state);
    return (selfLp: selfLp, opponentLp: opponentLp);
  }

  /// 处理卡片移动消息，先移除旧位置，再写入新位置。
  ///
  /// 对方手牌隐私：对方「卡组→手牌」的移动只记数量（存 0 占位），
  /// 不落地明文卡密；后续若服务端以 MSG_CONFIRM_CARDS 展示该卡，
  /// revealDeckToHandDraw / syncConfirmedCard 才会写入真实卡密。
  ///
  /// 返回值：需要播抽卡动画时的展示方（对方「卡组→手牌」），否则 null。
  /// 叠放素材移动的修正：
  ///
  /// 协议里超量素材挂在宿主下面时用 isOverlay 标记，且 location 字段仍是
  /// 宿主所在区域（宿主还在额外卡组时，mask 后 location 就是 EXTRA=0x40）。
  /// 原实现忽略 isOverlay：
  /// - 素材叠放到宿主（to.isOverlay）被当成普通移动写进目的地区域列表——
  ///   于是主卡组怪兽被塞进额外卡组列表（实机：查看对手额外一堆不是额外的
  ///   怪兽）；宿主在场上时还会把宿主立牌覆盖成素材卡。
  /// - 素材从宿主取下（from.isOverlay）会按宿主槽位从场上/手牌移除，把宿主
  ///   本身从场地删掉。
  ///
  /// 这里按 isOverlay 分开：叠放移动只维护宿主 overlayCount 与面板事实，
  /// 不进入目的地区域列表、不写额外/墓地/除外列表。
  int? applyMove(MsgMove msg) {
    final fromOverlay = msg.from.isOverlay;
    final toOverlay = msg.to.isOverlay;
    final fromDeck = !fromOverlay && (msg.from.location & CARD_ZONE_DECK) != 0;
    final toHand = !toOverlay && (msg.to.location & CARD_ZONE_HAND) != 0;
    final isOpponentDeckToHand =
        fromDeck && toHand && msg.to.controller != state.myController;
    // 飞牌事件数据必须在移除前捕获：from 位置的字段卡可补充卡码
    // （MSG_MOVE code<=0 时），涉及对方手牌的移动恒置 0（隐私占位，
    // 与 isOpponentDeckToHand 同纪律的推广）。
    final involvesOpponentHand =
        ((msg.from.location & CARD_ZONE_HAND) != 0 &&
            msg.from.controller != state.myController) ||
        (toHand && msg.to.controller != state.myController);
    var eventCode = msg.code;
    if (eventCode <= 0) {
      eventCode =
          state
              .fieldCards[zoneKeyOf(
                msg.from.controller,
                msg.from.location,
                msg.from.sequence,
              )]
              ?.code ??
          _visibleCodeAt(msg.from);
    }
    if (involvesOpponentHand) eventCode = 0;
    // 一次性合成新快照，**中间态不外发**。
    //
    // 表现层（duel_room3 的 3D 立牌）要在同一帧里同时看到三件事才能演出
    // 正确的离场轨迹：旧卡槽消失、新卡槽出现、cardMoveEvent 指明去向。
    // 若照旧拆成「先删后加再写事件」三次 state= 赋值，第一条通知到达时
    // 事件还没生成，立牌只能落到「原地倒地」兜底（送墓/回卡组/回额外
    // 三条完全不同的轨迹就全丢了）。
    var next = state;
    if (!fromOverlay) {
      next = _removeCardFromLocation(
        next,
        msg.from.controller,
        msg.from.location,
        msg.from.sequence,
      );
    } else if ((msg.from.location & (CARD_ZONE_MZONE | CARD_ZONE_SZONE)) != 0) {
      // 叠放素材从场上宿主取下：宿主本身不动，只减素材数。
      final hostKey = state.fieldCardKey(
        msg.from.controller,
        msg.from.location,
        msg.from.sequence,
      );
      final host = next.fieldCards[hostKey];
      if (host != null && host.overlayCount > 0) {
        next = next.copyWith(
          fieldCards: {
            ...next.fieldCards,
            hostKey: host.copyWith(overlayCount: host.overlayCount - 1),
          },
        );
      }
    }
    if (!toOverlay) {
      next = _addCardToLocation(
        next,
        isOpponentDeckToHand ? 0 : msg.code,
        msg.to.controller,
        msg.to.location,
        msg.to.sequence,
        msg.to.position,
      );
    } else if ((msg.to.location & (CARD_ZONE_MZONE | CARD_ZONE_SZONE)) != 0) {
      // 叠放到场上宿主下面：不加进目的地区域，只给宿主累加素材数
      // （宿主还在额外卡组时等它入场后的卡片更新来补）。
      final hostKey = state.fieldCardKey(
        msg.to.controller,
        msg.to.location,
        msg.to.sequence,
      );
      final host = next.fieldCards[hostKey];
      if (host != null) {
        next = next.copyWith(
          fieldCards: {
            ...next.fieldCards,
            hostKey: host.copyWith(overlayCount: host.overlayCount + 1),
          },
        );
      }
    }
    if (msg.code > 0 && !isOpponentDeckToHand) {
      unawaited(_cardInfo.ensureCardInfo(msg.code));
    }
    // 飞牌事件：抽卡（卡组→手牌）走抽卡动画事件，不重复生成 CardMoveEvent。
    // 叠放到仍在额外卡组的宿主（超量召唤途中）也不生成——目的地的
    // location 只是宿主临时位置，不是「送入额外卡组」。
    final overlayToExtra =
        toOverlay &&
        (msg.to.location & (CARD_ZONE_EXTRA | CARD_ZONE_DECK)) != 0;
    if (!(fromDeck && toHand) && !overlayToExtra) {
      final event = CardMoveEvent(
        id: next.cardMoveTick + 1,
        code: eventCode,
        fromController: msg.from.controller,
        fromLocation: msg.from.location,
        fromSequence: msg.from.sequence,
        toController: msg.to.controller,
        toLocation: msg.to.location,
        toSequence: msg.to.sequence,
      );
      next = next.copyWith(cardMoveEvent: event, cardMoveTick: event.id);
    }
    next = _pruneRelations(next);
    state = next;
    return isOpponentDeckToHand ? msg.to.controller : null;
  }

  /// 同步禁用区域状态。
  void applyFieldDisabled(MsgFieldDisabled msg) {
    var cards = state.fieldCards;
    var changed = false;
    for (final action in msg.actions) {
      final key = state.fieldCardKey(
        action.controller,
        action.zone,
        action.sequence,
      );
      final current = cards[key];
      if (current == null) continue;
      if (!changed) {
        cards = {...cards};
        changed = true;
      }
      cards[key] = current.copyWith(disabled: action.disabled);
    }
    if (changed) {
      state = state.copyWith(fieldCards: cards);
    }
  }

  /// 更新战斗结算后场上怪兽的攻守信息。
  void applyBattle(MsgBattle msg) {
    final cards = {...state.fieldCards};
    _writeBattleCardStats(
      cards,
      msg.attacker,
      msg.attackerAttack,
      msg.attackerDefense,
    );
    if (msg.hasDefender) {
      _writeBattleCardStats(
        cards,
        msg.defender,
        msg.defenderAttack,
        msg.defenderDefense,
      );
    }
    state = state.copyWith(fieldCards: cards);
  }

  // ──────────────────────────────────────────
  // 表现事件（由场地事实派生，统一归 board）
  // ──────────────────────────────────────────

  /// 对局结束或阶段推进时，延迟清掉残留的战斗演出。
  void scheduleBattlePresentationClear({
    Duration delay = const Duration(milliseconds: 900),
  }) {
    _battlePresentationTimer?.cancel();
    _battlePresentationTimer = Timer(delay, () {
      _battlePresentationTimer = null;
      if (_disposed) return;
      state = state.copyWith(
        battlePresentation: null,
        lastAttackFrom: null,
        lastAttackTo: null,
      );
    });
  }

  /// 对局结束：停掉战斗演出的清理计时器。
  void cancelBattlePresentationTimer() {
    _battlePresentationTimer?.cancel();
    _battlePresentationTimer = null;
  }

  /// 抽卡动画事件：id 取单调 tick，展示层按 tick diff 或队列消费。
  void emitDrawAnimation({
    required int player,
    required List<int> codes,
    required int turnCount,
  }) {
    final event = DrawAnimationEvent(
      id: state.drawAnimationTick + 1,
      player: player,
      codes: codes,
      turnCount: turnCount,
    );
    state = state.copyWith(
      drawAnimationEvent: event,
      drawAnimationTick: event.id,
    );
  }

  /// MSG_CONFIRM_CARDS 揭示对手刚检索到手牌的卡时，更新当前动画事件为可见。
  void revealDeckToHandDraw(List<CardInfo> cards) {
    final current = state.drawAnimationEvent;
    if (current == null || current.player == state.myController) return;
    for (final card in cards) {
      if (card.controller == current.player &&
          (card.location & CARD_ZONE_HAND) != 0 &&
          card.code > 0) {
        // 保留本次抽/检索事件的张数：只把其中一个占位码替换为揭示的卡码，
        // 不能用单卡 codes 覆盖整批事件，否则动画移动数量会和实际手牌变化脱节。
        final codes = List<int>.of(current.codes);
        if (codes.isEmpty) {
          codes.add(card.code);
        } else {
          final slot = codes.indexOf(0);
          codes[slot >= 0 ? slot : 0] = card.code;
        }
        state = state.copyWith(
          drawAnimationEvent: current.copyWith(codes: codes, revealCard: true),
        );
        return;
      }
    }
  }

  /// 从公开/己方已知的来源位置补一个可见卡码（MSG_MOVE code<=0 时）。
  ///
  /// 对方手牌/卡组/额外卡组保持 0（隐私）；己方手牌与双方墓地/除外是
  /// 场上可见或已公开事实，可用于让移动动画显示卡面而不是误判为卡背。
  int _visibleCodeAt(CardLocation loc) {
    final seq = loc.sequence;
    if (seq < 0) return 0;
    if ((loc.location & CARD_ZONE_HAND) != 0) {
      if (loc.controller != state.myController) return 0;
      return seq < state.selfHand.length ? state.selfHand[seq] : 0;
    }
    if ((loc.location & CARD_ZONE_GRAVE) != 0) {
      final codes = loc.controller == state.myController
          ? state.selfGraveCodes
          : state.opponentGraveCodes;
      return seq < codes.length ? codes[seq] : 0;
    }
    if ((loc.location & CARD_ZONE_REMOVED) != 0) {
      final codes = loc.controller == state.myController
          ? state.selfRemovedCodes
          : state.opponentRemovedCodes;
      return seq < codes.length ? codes[seq] : 0;
    }
    return 0;
  }

  /// MSG_SWAP：场上交换（位置变化由后续 MOVE 体现，这里只推「抖一下」）。
  void emitSwap() {
    state = state.copyWith(swapTick: state.swapTick + 1);
  }

  // ───────────────────────── 对象 / 装备关系反馈 ─────────────────────────

  String _relationKeyOf(CardLocation loc) =>
      state.fieldCardKey(loc.controller, loc.location, loc.sequence);

  /// 清掉 source/target 已经不在场上的关系，避免残留连线/目标环。
  DuelBoardState _pruneRelations(DuelBoardState next) {
    final validKeys = next.fieldCards.keys.toSet();
    final targets = next.effectTargetKeys.where(validKeys.contains).toSet();
    final links = next.cardLinks
        .where(
          (link) =>
              validKeys.contains(link.sourceKey) &&
              validKeys.contains(link.targetKey),
        )
        .toSet();
    if (targets.length == next.effectTargetKeys.length &&
        links.length == next.cardLinks.length) {
      return next;
    }
    return next.copyWith(effectTargetKeys: targets, cardLinks: links);
  }

  void _emitRelationEvent(
    DuelRelationEventType type,
    List<String> targets, {
    String? sourceKey,
  }) {
    final id = state.relationTick + 1;
    state = state.copyWith(
      relationTick: id,
      relationEvent: DuelRelationEvent(
        id: id,
        type: type,
        sourceKey: sourceKey,
        targetKeys: targets,
      ),
    );
  }

  void _cancelRelationExpiry() {
    _relationTimer?.cancel();
    _relationTimer = null;
  }

  void _scheduleRelationExpiry() {
    _relationTimer?.cancel();
    _relationTimer = Timer(relationFeedbackHold, _expireTransientRelations);
  }

  /// 瞬时关系到期：清掉所有目标环与「取对象」连线；装备连线与 MSG_EQUIP
  /// 产生的持续关系不动（它们由离场 prune / 重新装备覆盖来回收）。
  void _expireTransientRelations() {
    _relationTimer = null;
    if (_disposed) return;
    final links = state.cardLinks
        .where((link) => link.kind != DuelCardLinkKind.cardTarget)
        .toSet();
    if (state.effectTargetKeys.isEmpty &&
        links.length == state.cardLinks.length) {
      return;
    }
    state = state.copyWith(effectTargetKeys: const {}, cardLinks: links);
  }

  /// MSG_BECOME_TARGET：多张卡成为效果对象。
  void applyBecomeTarget(MsgBecomeTarget msg) {
    final keys = msg.locations.map(_relationKeyOf).toList();
    if (keys.isEmpty) return;
    state = state.copyWith(
      effectTargetKeys: {...state.effectTargetKeys, ...keys},
    );
    _emitRelationEvent(DuelRelationEventType.becomeTarget, keys);
    _scheduleRelationExpiry();
  }

  /// MSG_CARD_TARGET：source 与 target 建立取对象关系。
  void applyCardTarget(MsgCardTarget msg) {
    final sourceKey = _relationKeyOf(msg.source);
    final targetKey = _relationKeyOf(msg.target);
    final link = DuelCardLink(
      kind: DuelCardLinkKind.cardTarget,
      sourceKey: sourceKey,
      targetKey: targetKey,
    );
    state = state.copyWith(
      cardLinks: {...state.cardLinks, link},
      effectTargetKeys: {...state.effectTargetKeys, targetKey},
    );
    _emitRelationEvent(DuelRelationEventType.cardTarget, [
      targetKey,
    ], sourceKey: sourceKey);
    _scheduleRelationExpiry();
  }

  /// MSG_CANCEL_TARGET：取消 source 到 target 的取对象关系。
  void applyCancelTarget(MsgCancelTarget msg) {
    final sourceKey = _relationKeyOf(msg.source);
    final targetKey = _relationKeyOf(msg.target);
    final link = DuelCardLink(
      kind: DuelCardLinkKind.cardTarget,
      sourceKey: sourceKey,
      targetKey: targetKey,
    );
    final links = {...state.cardLinks}..remove(link);
    final targets = {...state.effectTargetKeys}..remove(targetKey);
    state = state.copyWith(cardLinks: links, effectTargetKeys: targets);
    _emitRelationEvent(DuelRelationEventType.cancelTarget, [
      targetKey,
    ], sourceKey: sourceKey);
  }

  /// MSG_EQUIP：装备卡 source 装备到 target（同来源旧装备关系覆盖）。
  void applyEquip(MsgEquip msg) {
    final sourceKey = _relationKeyOf(msg.source);
    final targetKey = _relationKeyOf(msg.target);
    final links =
        state.cardLinks
            .where(
              (link) =>
                  !(link.kind == DuelCardLinkKind.equip &&
                      link.sourceKey == sourceKey),
            )
            .toSet()
          ..add(
            DuelCardLink(
              kind: DuelCardLinkKind.equip,
              sourceKey: sourceKey,
              targetKey: targetKey,
            ),
          );
    state = state.copyWith(cardLinks: links);
    _emitRelationEvent(DuelRelationEventType.equip, [
      targetKey,
    ], sourceKey: sourceKey);
  }

  /// MSG_SWAP_GRAVE_DECK：墓地与卡组交换（[player] 的一对区域之间飞牌）。
  void emitSwapGraveDeck(int player) {
    state = state.copyWith(
      graveDeckSwapPlayer: player,
      graveDeckSwapTick: state.graveDeckSwapTick + 1,
    );
  }

  /// MSG_AI_NAME：对手 AI 名称（落到 HUD 名牌）。
  void emitAiName(String name) {
    state = state.copyWith(aiName: name, aiNameTick: state.aiNameTick + 1);
  }

  /// MSG_SIBYL_NAME：神托昵称（替换双方名牌文案）。
  void emitSibylName({required String self, required String opp}) {
    state = state.copyWith(
      sibylSelfName: self,
      sibylOppName: opp,
      sibylNameTick: state.sibylNameTick + 1,
    );
  }

  /// 召唤中（MSG_SUMMONING 等）：只记待完成的槽位，完成后才播特效。
  String? handleSummoning(dynamic data) {
    final msg = data as MsgSummoning;
    state = state.copyWith(
      lastSummonKey: zoneKeyOf(
        msg.location.controller,
        msg.location.location,
        msg.location.sequence,
      ),
    );
    unawaited(_cardInfo.ensureCardInfo(msg.code));
    final name = _cardInfo.getCardInfo(msg.code)?.name ?? '怪兽';
    return name;
  }

  void handleSummonPreparing(
    int code,
    CardLocation location, {
    required String actionLabel,
  }) {
    state = state.copyWith(
      lastSummonKey: zoneKeyOf(
        location.controller,
        location.location,
        location.sequence,
      ),
    );
    if (code > 0) {
      unawaited(_cardInfo.ensureCardInfo(code));
    }
  }

  void handleSummonFinished(String actionLabel) {
    final key = state.lastSummonKey;
    if (key != null) {
      _emitSummonEffect(key, actionLabel);
    }
    state = state.copyWith(lastSummonKey: null);
  }

  /// 依据完成消息与卡数据推断特效类型并发事件（SUMMONED 时机播放）。
  void _emitSummonEffect(String slotId, String actionLabel) {
    final code = state.fieldCards[slotId]?.code ?? 0;
    final type = resolveSummonEffectType(
      actionLabel,
      code > 0 ? _cardInfo.getCardInfo(code) : null,
    );
    state = state.copyWith(
      summonEffectEvent: SummonEffectEvent(
        id: state.summonEffectTick + 1,
        code: code,
        zoneKey: slotId,
        type: type,
      ),
      summonEffectTick: state.summonEffectTick + 1,
    );
  }

  void handleSet(MsgSet msg) {
    if (msg.code > 0) {
      unawaited(_cardInfo.ensureCardInfo(msg.code));
    }
    // 盖放尘雾特效（背面放置不升卡图；对手盖放 code 未知为 0）。
    state = state.copyWith(
      summonEffectEvent: SummonEffectEvent(
        id: state.summonEffectTick + 1,
        code: msg.code,
        zoneKey: zoneKeyOf(
          msg.location.controller,
          msg.location.location,
          msg.location.sequence,
        ),
        type: SummonEffectType.set,
      ),
      summonEffectTick: state.summonEffectTick + 1,
    );
  }

  /// MSG_ATTACK（攻击宣言）：记录攻击起止与攻击事件序号。
  void handleAttack(dynamic data) {
    final msg = data as MsgAttack;
    final from = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final to = msg.target != null
        ? zoneKeyOf(
            msg.target!.controller,
            msg.target!.location,
            msg.target!.sequence,
          )
        : null;
    final attackerCard = state.fieldCards[from];
    final defenderCard = to == null ? null : state.fieldCards[to];
    final attackerName = fieldCardName(from);
    _battlePresentationTimer?.cancel();
    state = state.copyWith(
      lastAttackFrom: from,
      lastAttackTo: to,
      attackEventId: state.attackEventId + 1,
      battlePresentation: BattlePresentation(
        attackerZoneKey: from,
        defenderZoneKey: to,
        attackerName: attackerName,
        defenderName: to == null ? null : fieldCardName(to),
        // 宣言阶段即带上场上已知攻防（MSG_BATTLE 到达后以服务端数值
        // 覆盖）：信息牌不再经过「ATK ?」占位期；里侧守备攻防本身
        // 未知（null），维持 '?' 语义。
        attackerAttack: attackerCard?.attack,
        attackerDefense: attackerCard?.defense,
        attackerPosition: attackerCard?.position,
        defenderAttack: defenderCard?.attack,
        defenderDefense: defenderCard?.defense,
        defenderPosition: defenderCard?.position,
      ),
    );
  }

  /// MSG_BATTLE 的表现部分：用服务端结算值覆盖战斗信息牌。
  void applyBattlePresentation(MsgBattle msg) {
    final attackerZoneKey = zoneKeyOf(
      msg.attacker.controller,
      msg.attacker.location,
      msg.attacker.sequence,
    );
    final defenderZoneKey = msg.hasDefender
        ? zoneKeyOf(
            msg.defender.controller,
            msg.defender.location,
            msg.defender.sequence,
          )
        : null;
    final base =
        state.battlePresentation ??
        BattlePresentation(
          attackerZoneKey: attackerZoneKey,
          defenderZoneKey: defenderZoneKey,
          attackerName: fieldCardName(attackerZoneKey),
          defenderName: defenderZoneKey == null
              ? null
              : fieldCardName(defenderZoneKey),
        );
    final presentation = base.copyWith(
      attackerZoneKey: attackerZoneKey,
      defenderZoneKey: defenderZoneKey,
      attackerName: fieldCardName(attackerZoneKey),
      defenderName: defenderZoneKey == null
          ? null
          : fieldCardName(defenderZoneKey),
      attackerAttack: msg.attackerAttack,
      attackerDefense: msg.attackerDefense,
      attackerPosition: msg.attackerPosition,
      defenderAttack: msg.hasDefender ? msg.defenderAttack : null,
      defenderDefense: msg.hasDefender ? msg.defenderDefense : null,
      defenderPosition: msg.hasDefender ? msg.defenderPosition : null,
    );
    state = state.copyWith(battlePresentation: presentation);
  }

  void _writeBattleCardStats(
    Map<String, FieldCard> cards,
    CardLocation location,
    int attack,
    int defense,
  ) {
    final key = state.fieldCardKey(
      location.controller,
      location.location,
      location.sequence,
    );
    final current = cards[key];
    if (current == null) return;
    cards[key] = current.copyWith(attack: attack, defense: defense);
  }

  /// 处理表示形式变化。
  void applyPosChange(MsgPosChange msg) {
    final key = state.fieldCardKey(
      msg.cardInfo.controller,
      msg.cardInfo.location,
      msg.cardInfo.sequence,
    );
    final card = state.fieldCards[key];
    if (card == null) return;
    console.log(
      'applyPosChange: code=${card.code} c=${msg.cardInfo.controller} '
      'z=${card.zone} s=${card.sequence} '
      'pos=${card.position}->${msg.curPosition}',
    );
    state = state.copyWith(
      fieldCards: {
        ...state.fieldCards,
        key: card.copyWith(position: msg.curPosition),
      },
    );
  }

  /// 处理洗手牌消息（手牌内容归 board，洗牌状态与信号归 shuffle）。
  void applyShuffleHand(MsgShuffleHand msg) {
    if (msg.player == state.myController) {
      state = state.copyWith(selfHand: [...msg.cards]);
    } else {
      state = state.copyWith(opponentHand: List.filled(msg.count, 0));
    }
  }

  /// 按消息内容把卡片更新写回到对应区域。
  ///
  /// [fallback] 用于怪兽区整区快照重建时回退快照里不包含的字段
  /// （attack/defense/name/position）：清空重建后 [current] 为 null，
  /// 靠旧卡兜底，避免攻击力徽章消失或里侧卡状态丢失。
  void _applyUpdateAction({
    required int controller,
    required int zone,
    required int sequence,
    required int position,
    required int code,
    required MsgUpdateAction action,
    FieldCard? fallback,
  }) {
    if (zone & CARD_ZONE_HAND != 0) {
      final isSelf = controller == state.myController;
      final hand = [...(isSelf ? state.selfHand : state.opponentHand)];
      while (hand.length <= sequence) {
        hand.add(0);
      }
      if (code > 0) {
        hand[sequence] = code;
        if (isSelf) {
          unawaited(_cardInfo.ensureCardInfo(code));
        }
      }
      state = isSelf
          ? state.copyWith(selfHand: hand)
          : state.copyWith(opponentHand: hand);
      return;
    }

    if (zone & CARD_ZONE_DECK != 0) {
      _syncZoneCount(controller, zone, sequence);
      return;
    }

    if (zone & CARD_ZONE_EXTRA != 0) {
      _syncZoneCount(controller, zone, sequence, code: code);
      return;
    }

    if (zone & CARD_ZONE_GRAVE != 0) {
      _syncZoneCount(controller, zone, sequence, code: code);
      return;
    }

    if (zone & CARD_ZONE_REMOVED != 0) {
      _syncZoneCount(controller, zone, sequence, code: code);
      return;
    }

    if (state.isOnFieldLocation(zone)) {
      final key = state.fieldCardKey(controller, zone, sequence);
      final card = _fieldCardFromAction(
        controller: controller,
        zone: zone,
        sequence: sequence,
        position: position,
        code: code,
        action: action,
        previous: state.fieldCards[key] ?? fallback,
      );
      state = state.copyWith(fieldCards: {...state.fieldCards, key: card});
    }
  }

  /// 一条「场上卡」更新 → 合成后的卡片（**不提交状态**）。
  ///
  /// 抽出来是为了让整区快照能一次性提交（见 [_applyFieldZoneSnapshot]）：
  /// 单卡增量与整区重建共用同一套字段回退规则，避免两处逻辑漂移。
  FieldCard _fieldCardFromAction({
    required int controller,
    required int zone,
    required int sequence,
    required int position,
    required int code,
    required MsgUpdateAction action,
    FieldCard? previous,
  }) {
    final normalizedZone = DuelBoardState.normalizeZone(zone);
    final normalizedSequence = DuelBoardState.normalizeSequence(zone, sequence);
    // 整区重建后 current 为 null，回退到旧卡（previous）补齐快照未带的字段。
    final base = previous;
    final effectiveCode = code > 0 ? code : (base?.code ?? 0);
    final overlayCount = action.overlayCards.isNotEmpty
        ? action.overlayCards.length
        : (base?.overlayCount ?? 0);
    final card = FieldCard(
      code: effectiveCode,
      controller: controller,
      zone: normalizedZone,
      sequence: normalizedSequence,
      position: position != 0 ? position : (base?.position ?? 0),
      overlayCount: overlayCount,
      disabled: base?.disabled ?? false,
      level: action.level ?? base?.level,
      attack: action.attack ?? base?.attack,
      defense: action.defense ?? base?.defense,
      // 协议对非对应类别会下发 0（如普通怪兽 rank=0/link=0），只有正值才覆盖。
      rank: action.rank != null && action.rank! > 0
          ? action.rank
          : base?.rank,
      link: action.link != null && action.link! > 0
          ? action.link
          : base?.link,
      lscale: action.lscale != null && action.lscale! > 0
          ? action.lscale
          : base?.lscale,
      rscale: action.rscale != null && action.rscale! > 0
          ? action.rscale
          : base?.rscale,
      baseAttack: action.baseAttack ?? base?.baseAttack,
      baseDefense: action.baseDefense ?? base?.baseDefense,
      name: base?.name,
      // counters 有 UPDATE_FLAG_COUNTERS 时是权威快照；否则沿用旧值。
      counters: action.hasCounters
          ? action.counters
          : (base?.counters ?? const {}),
    );
    // 里侧卡（code<=0）或攻击力从旧卡回退时打印，便于定位卡背/攻击力缺失问题。
    final atkFallbackHit = action.attack == null && base?.attack != null;
    if (effectiveCode <= 0 || atkFallbackHit) {
      console.log(
        'applyUpdateField: c=$controller z=$normalizedZone '
        's=$normalizedSequence code=$effectiveCode '
        'pos=${position != 0 ? position : (base?.position ?? 0)} '
        'atk=${action.attack ?? base?.attack} '
        'def=${action.defense ?? base?.defense}'
        '${atkFallbackHit ? ' (atkFallback)' : ''}',
      );
    }
    if (effectiveCode > 0) {
      unawaited(_cardInfo.ensureCardInfo(effectiveCode));
    }
    return card;
  }

  /// 根据区域序号推导该区域当前至少应有多少张卡。
  void _syncZoneCount(int controller, int zone, int sequence, {int? code}) {
    final nextCount = sequence + 1;
    final isSelf = controller == state.myController;
    if (zone & CARD_ZONE_DECK != 0) {
      state = isSelf
          ? state.copyWith(
              selfDeck: state.selfDeck < nextCount ? nextCount : state.selfDeck,
            )
          : state.copyWith(
              oppDeck: state.oppDeck < nextCount ? nextCount : state.oppDeck,
            );
      return;
    }
    if (zone & CARD_ZONE_EXTRA != 0) {
      final codes = _upsertZoneCode(
        isSelf ? state.selfExtraCodes : state.opponentExtraCodes,
        sequence,
        code,
      );
      state = isSelf
          ? state.copyWith(
              selfExtraCodes: codes,
              selfExtra: state.selfExtra < nextCount
                  ? nextCount
                  : state.selfExtra,
            )
          : state.copyWith(
              opponentExtraCodes: codes,
              oppExtra: state.oppExtra < nextCount ? nextCount : state.oppExtra,
            );
      if (code != null && code > 0) {
        unawaited(_cardInfo.ensureCardInfo(code));
      }
      return;
    }
    if (zone & CARD_ZONE_GRAVE != 0) {
      final codes = _upsertZoneCode(
        isSelf ? state.selfGraveCodes : state.opponentGraveCodes,
        sequence,
        code,
      );
      state = isSelf
          ? state.copyWith(
              selfGraveCodes: codes,
              selfGrave: state.selfGrave < nextCount
                  ? nextCount
                  : state.selfGrave,
            )
          : state.copyWith(
              opponentGraveCodes: codes,
              oppGrave: state.oppGrave < nextCount ? nextCount : state.oppGrave,
            );
      if (code != null && code > 0) {
        unawaited(_cardInfo.ensureCardInfo(code));
      }
      return;
    }
    if (zone & CARD_ZONE_REMOVED != 0) {
      final codes = _upsertZoneCode(
        isSelf ? state.selfRemovedCodes : state.opponentRemovedCodes,
        sequence,
        code,
      );
      state = isSelf
          ? state.copyWith(
              selfRemovedCodes: codes,
              selfRemoved: state.selfRemoved < nextCount
                  ? nextCount
                  : state.selfRemoved,
            )
          : state.copyWith(
              opponentRemovedCodes: codes,
              oppRemoved: state.oppRemoved < nextCount
                  ? nextCount
                  : state.oppRemoved,
            );
      if (code != null && code > 0) {
        unawaited(_cardInfo.ensureCardInfo(code));
      }
    }
  }

  List<int> _upsertZoneCode(List<int> list, int sequence, int? code) {
    final next = [...list];
    while (next.length <= sequence) {
      next.add(0);
    }
    if (code != null && code > 0) {
      next[sequence] = code;
    }
    return next;
  }

  void setKnownSelfExtraDeckCodes(List<int> codes) {
    if (state.selfExtraCodes.isEmpty) {
      state = state.copyWith(
        knownSelfExtraDeckCodes: [...codes],
        selfExtraCodes: [...codes],
        selfExtra: codes.length,
      );
      return;
    }
    final next = [...state.selfExtraCodes];
    for (var i = 0; i < next.length && i < codes.length; i++) {
      if (next[i] <= 0) {
        next[i] = codes[i];
      }
    }
    state = state.copyWith(
      knownSelfExtraDeckCodes: [...codes],
      selfExtraCodes: next,
    );
  }

  DuelBoardState _withZoneCodeList(
    DuelBoardState s,
    int controller,
    int location,
    List<int> codes,
  ) {
    final isSelf = controller == s.myController;
    if (location & CARD_ZONE_EXTRA != 0) {
      return isSelf
          ? s.copyWith(selfExtraCodes: codes)
          : s.copyWith(opponentExtraCodes: codes);
    }
    if (location & CARD_ZONE_GRAVE != 0) {
      return isSelf
          ? s.copyWith(selfGraveCodes: codes)
          : s.copyWith(opponentGraveCodes: codes);
    }
    return isSelf
        ? s.copyWith(selfRemovedCodes: codes)
        : s.copyWith(opponentRemovedCodes: codes);
  }

  /// 从指定区域移除一张卡，并维护关联计数。
  DuelBoardState _removeCardFromLocation(
    DuelBoardState s,
    int controller,
    int location,
    int sequence,
  ) {
    final isSelf = controller == s.myController;
    if (location & CARD_ZONE_HAND != 0) {
      final hand = isSelf ? s.selfHand : s.opponentHand;
      if (sequence >= hand.length) return s;
      final next = [...hand]..removeAt(sequence);
      return isSelf
          ? s.copyWith(selfHand: next)
          : s.copyWith(opponentHand: next);
    }
    if (s.isOnFieldLocation(location)) {
      final cards = {...s.fieldCards}
        ..remove(s.fieldCardKey(controller, location, sequence));
      return s.copyWith(fieldCards: cards);
    }
    if (location & CARD_ZONE_GRAVE != 0) {
      final list = s.zoneCodeListFor(controller, location);
      List<int>? next;
      if (list != null && sequence < list.length) {
        next = [...list]..removeAt(sequence);
      }
      return isSelf
          ? s.copyWith(
              selfGraveCodes: next ?? s.selfGraveCodes,
              selfGrave: s.selfGrave > 0 ? s.selfGrave - 1 : 0,
            )
          : s.copyWith(
              opponentGraveCodes: next ?? s.opponentGraveCodes,
              oppGrave: s.oppGrave > 0 ? s.oppGrave - 1 : 0,
            );
    }
    if (location & CARD_ZONE_REMOVED != 0) {
      final list = s.zoneCodeListFor(controller, location);
      List<int>? next;
      if (list != null && sequence < list.length) {
        next = [...list]..removeAt(sequence);
      }
      return isSelf
          ? s.copyWith(
              selfRemovedCodes: next ?? s.selfRemovedCodes,
              selfRemoved: s.selfRemoved > 0 ? s.selfRemoved - 1 : 0,
            )
          : s.copyWith(
              opponentRemovedCodes: next ?? s.opponentRemovedCodes,
              oppRemoved: s.oppRemoved > 0 ? s.oppRemoved - 1 : 0,
            );
    }
    if (location & CARD_ZONE_DECK != 0) {
      // 卡组计数下限为 0：乱序/重复的 MSG_MOVE 不应把计数打成负数。
      return isSelf
          ? s.copyWith(selfDeck: s.selfDeck > 0 ? s.selfDeck - 1 : 0)
          : s.copyWith(oppDeck: s.oppDeck > 0 ? s.oppDeck - 1 : 0);
    }
    if (location & CARD_ZONE_EXTRA != 0) {
      final list = s.zoneCodeListFor(controller, location);
      List<int>? next;
      if (list != null && sequence < list.length) {
        next = [...list]..removeAt(sequence);
      }
      return isSelf
          ? s.copyWith(
              selfExtraCodes: next ?? s.selfExtraCodes,
              selfExtra: s.selfExtra > 0 ? s.selfExtra - 1 : 0,
            )
          : s.copyWith(
              opponentExtraCodes: next ?? s.opponentExtraCodes,
              oppExtra: s.oppExtra > 0 ? s.oppExtra - 1 : 0,
            );
    }
    return s;
  }

  /// 向指定区域写入一张卡，并维护关联计数。
  DuelBoardState _addCardToLocation(
    DuelBoardState s,
    int code,
    int controller,
    int location,
    int sequence,
    int position,
  ) {
    final isSelf = controller == s.myController;
    if (location & CARD_ZONE_HAND != 0) {
      return isSelf
          ? s.copyWith(selfHand: [...s.selfHand, code])
          : s.copyWith(opponentHand: [...s.opponentHand, code]);
    }
    if (s.isOnFieldLocation(location)) {
      final normalizedZone = DuelBoardState.normalizeZone(location);
      final normalizedSequence = DuelBoardState.normalizeSequence(
        location,
        sequence,
      );
      final key = s.fieldCardKey(controller, location, sequence);
      final cards = s.fieldCards;
      return s.copyWith(
        fieldCards: {
          ...cards,
          key: FieldCard(
            code: code,
            controller: controller,
            zone: normalizedZone,
            sequence: normalizedSequence,
            position: position,
            disabled: false,
          ),
        },
      );
    }
    if (location & CARD_ZONE_GRAVE != 0 ||
        location & CARD_ZONE_REMOVED != 0 ||
        location & CARD_ZONE_EXTRA != 0) {
      final list = s.zoneCodeListFor(controller, location);
      List<int>? next;
      if (list != null) {
        next = [...list];
        while (next.length < sequence) {
          next.add(0);
        }
        if (sequence <= next.length) {
          next.insert(sequence, code);
        }
      }
      if (location & CARD_ZONE_GRAVE != 0) {
        return isSelf
            ? s.copyWith(
                selfGraveCodes: next ?? s.selfGraveCodes,
                selfGrave: s.selfGrave + 1,
              )
            : s.copyWith(
                opponentGraveCodes: next ?? s.opponentGraveCodes,
                oppGrave: s.oppGrave + 1,
              );
      }
      if (location & CARD_ZONE_REMOVED != 0) {
        return isSelf
            ? s.copyWith(
                selfRemovedCodes: next ?? s.selfRemovedCodes,
                selfRemoved: s.selfRemoved + 1,
              )
            : s.copyWith(
                opponentRemovedCodes: next ?? s.opponentRemovedCodes,
                oppRemoved: s.oppRemoved + 1,
              );
      }
      return isSelf
          ? s.copyWith(
              selfExtraCodes: next ?? s.selfExtraCodes,
              selfExtra: s.selfExtra + 1,
            )
          : s.copyWith(
              opponentExtraCodes: next ?? s.opponentExtraCodes,
              oppExtra: s.oppExtra + 1,
            );
    }
    if (location & CARD_ZONE_DECK != 0) {
      return isSelf
          ? s.copyWith(selfDeck: s.selfDeck + 1)
          : s.copyWith(oppDeck: s.oppDeck + 1);
    }
    return s;
  }

  /// 表示形式变更消息：应用后返回该槽位的新卡片快照（战报要卡名）。
  FieldCard? handlePosChange(dynamic data) {
    final msg = data as MsgPosChange;
    applyPosChange(msg);
    final key = state.fieldCardKey(
      msg.cardInfo.controller,
      msg.cardInfo.location,
      msg.cardInfo.sequence,
    );
    return state.fieldCards[key];
  }

  void syncConfirmedCard(CardInfo card) {
    final code = card.code;
    if (code <= 0) {
      return;
    }
    // 叠放素材不是常规区域里的卡：确认展示它时不能按宿主的 location
    // 写进额外/墓地/除外列表（读卡信息时 location 是原始字节，带 OVERLAY 位）。
    if ((card.location & LOCATION_OVERLAY) != 0) {
      return;
    }

    final controller = card.controller;
    final location = card.location;
    final sequence = card.sequence;
    final isSelf = controller == state.myController;

    if (location & CARD_ZONE_HAND != 0) {
      final hand = [...(isSelf ? state.selfHand : state.opponentHand)];
      while (hand.length <= sequence) {
        hand.add(0);
      }
      hand[sequence] = code;
      state = isSelf
          ? state.copyWith(selfHand: hand)
          : state.copyWith(opponentHand: hand);
      return;
    }

    if (location & CARD_ZONE_GRAVE != 0 ||
        location & CARD_ZONE_REMOVED != 0 ||
        location & CARD_ZONE_EXTRA != 0) {
      final list = state.zoneCodeListFor(controller, location);
      if (list != null) {
        final next = _upsertZoneCode(list, sequence, code);
        state = _withZoneCodeList(state, controller, location, next);
      }
      return;
    }

    if (state.isOnFieldLocation(location)) {
      final key = state.fieldCardKey(controller, location, sequence);
      final current = state.fieldCards[key];
      state = state.copyWith(
        fieldCards: {
          ...state.fieldCards,
          key: current != null
              ? current.copyWith(code: code)
              : FieldCard(
                  code: code,
                  controller: controller,
                  zone: DuelBoardState.normalizeZone(location),
                  sequence: DuelBoardState.normalizeSequence(
                    location,
                    sequence,
                  ),
                ),
        },
      );
    }
  }

  /// 指示物增量：ADD_COUNTER 用正 delta，REMOVE_COUNTER 用负 delta。
  /// 只处理场上卡；计数器归零时从 map 移除。
  void applyCounter(CardShortLocation location, int counterType, int delta) {
    if (!state.isOnFieldLocation(location.location)) return;
    final key = state.fieldCardKey(
      location.controller,
      location.location,
      location.sequence,
    );
    final card = state.fieldCards[key];
    if (card == null) return;
    state = state.copyWith(
      fieldCards: {
        ...state.fieldCards,
        key: card.withCounter(counterType, delta),
      },
    );
  }

  /// MSG_TAG_SWAP：Tag 模式队友上场，按快照重建该侧手牌/额外/卡组计数。
  ///
  /// 本方手牌/额外码是明文；对方手牌只保留张数占位（隐私），
  /// 额外卡组是公开区，码可以落地。
  void applyTagSwap(MsgTagSwap msg) {
    final isSelf = msg.player == state.myController;
    final handCodes = isSelf
        ? (msg.handCodes.length == msg.handCount
              ? msg.handCodes
              : List<int>.filled(msg.handCount, 0))
        : List<int>.filled(msg.handCount, 0);
    state = isSelf
        ? state.copyWith(
            selfHand: handCodes,
            selfDeck: msg.mainCount,
            selfExtra: msg.extraCount,
            selfExtraCodes: msg.extraCodes,
            knownSelfExtraDeckCodes: msg.extraCodes,
          )
        : state.copyWith(
            opponentHand: handCodes,
            oppDeck: msg.mainCount,
            oppExtra: msg.extraCount,
            opponentExtraCodes: msg.extraCodes,
          );
  }

  /// 按「区域 + 位置」反查该位置上的卡密（0 = 未知 / 卡背 / 越界）。
  ///
  /// 指示物/装备等消息只带位置，不含卡密；卡名还要经卡查库解析，所以这里
  /// 只返回**卡密**，名称解析留给调用方（router 的卡信息缓存）。
  /// 放在本类是因为它纯粹是场地事实的反查，router 不该自己拼区域分支。
  int cardCodeAt(int controller, int location, int sequence) {
    if ((location & CARD_ZONE_HAND) != 0) {
      final hand = controller == state.myController
          ? state.selfHand
          : state.opponentHand;
      return sequence >= 0 && sequence < hand.length ? hand[sequence] : 0;
    }
    if (state.isOnFieldLocation(location)) {
      final key = state.fieldCardKey(controller, location, sequence);
      return state.fieldCards[key]?.code ?? 0;
    }
    final list = state.zoneCodeListFor(controller, location);
    if (list == null || sequence < 0 || sequence >= list.length) return 0;
    return list[sequence];
  }

  /// 确认展示用：该卡位需要高亮时返回卡位 key，否则 null。
  ///
  /// 只有**里侧**的场上卡才需要高亮（「确认」把它翻成「展示」）；
  /// 已表侧的卡本来就公开，不需要额外提示。
  String? faceDownSlotKeyAt(int controller, int location, int sequence) {
    if (!state.isOnFieldLocation(location)) return null;
    final key = state.fieldCardKey(controller, location, sequence);
    final card = state.fieldCards[key];
    if (card == null) return null;
    return (card.position & POS_FACEUP) == 0 ? key : null;
  }

  /// 区域浏览器的「隐藏数量」展示值（该区域的张数）。
  ///
  /// 只依赖 board：按 zoneKey 的 switch 分支取六个计数之一，分支键是运行期
  /// 字面量，无法在 provider 层预先算出 select 表达式，所以整块 watch
  /// （[DuelBoardState] 是不可变 copyWith，未变字段复用同一实例，成本可接受）。
  int zoneHiddenCount(String zoneKey) {
    return switch (zoneKey) {
      'self_grave' => state.selfGrave,
      'opp_grave' => state.oppGrave,
      'self_removed' => state.selfRemoved,
      'opp_removed' => state.oppRemoved,
      'self_extra' => state.selfExtra,
      'opp_extra' => state.oppExtra,
      _ => 0,
    };
  }
}
