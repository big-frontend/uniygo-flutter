import 'dart:async';
import 'package:applog/console.dart' as console;

import 'package:biz/service_providers.dart';
import 'package:biz/ygo_sound_service.dart';
import 'package:resource_strings_mycard/ygo_strings_mycard.dart';
import 'package:duelink/duelink.dart';

import '../states/duel_notice.dart';
import '../states/random_event_state.dart';
import 'card_confirm_provider.dart';
import '../states/duel_attack_state.dart';
import '../states/duel_board_state.dart';
import '../states/duel_chain_state.dart';
import 'duel_attack_provider.dart';
import 'duel_board_provider.dart';
import 'duel_card_info_provider.dart';
import 'duel_chain_provider.dart';
import 'duel_lp_provider.dart';
import 'duel_shuffle_provider.dart';
import '../states/duel_field_helpers.dart';
import '../states/duel_status_state.dart';
import 'duel_status_provider.dart';
import 'duel_log_provider.dart';
import '../states/duel_log_state.dart';
import 'inspector_provider.dart';
import 'message_pump.dart';
import 'random_event_provider.dart';
import 'select_provider.dart';
import '../../replay/duel_recorder.dart';
import '../../replay/duel_recording_store.dart';
import '../../util/field_zone_key.dart' show zoneKeyOf;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'duel_message_router.g.dart';

/// 服务器消息路由器（按房间 ProviderScope 隔离）。
///
/// 取代原 DuelFieldController 的「消息分发」职责：在
/// duelServiceProvider.connect 之后调用 [DuelMessageRouter.start]，
/// 订阅对局消息流并把 MSG_* / STOC_* 分发到对应子状态 Notifier。
///
/// - 四个子状态（duelField / selectWindow / cardConfirm / fieldOverlay）
///   仍是唯一的状态持有者，写逻辑各归其 Notifier；
/// - 本 router 不持有任何 UI 状态，只做「流订阅 + 消息分发 + 音效」，
///   生命周期（取消订阅）交给 Riverpod 的 ref.onDispose；
/// - 跨状态的本地交互与菜单派生逻辑已内联到 DuelFieldPage。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；按房间 ProviderScope
/// override 隔离。
@Riverpod(keepAlive: true)
class DuelMessageRouter extends _$DuelMessageRouter {
  StreamSubscription<YgoStocMsg>? _msgSub;

  /// 本地录像采集器：由房间页在 start 后显式开启，回放页不开启。
  DuelRecorder? _recorder;
  bool _recordingEnabled = YgoSettingsState.defaults.recordDuels;

  /// 消息节奏泵：观战追赶/开局爆发时把消息摊平成自适应节奏逐条消费；
  /// 空闲时 0ms 直通。start() 重建，随订阅一起回收。
  MessagePump<YgoStocMsg>? _pump;

  /// 当前对局是否为观战局（MSG_START 的 isObserver 捕获，start() 复位）。
  /// 「跳到当前局面」仅观战局生效，玩家对局的开局爆发不应被静默吞掉。
  bool _isObserverDuel = false;

  /// 当前正在进行的召唤（MSG_SUMMONING / SP_SUMMONING / FLIP_SUMMONING）。
  /// 若在收到对应的 *_SUMMONED 前该卡离场，则视为召唤/特殊召唤被无效。
  String? _pendingSummonKey;
  String? _pendingSummonName;
  String? _pendingSummonAction;

  /// 节奏泵队列里是否有尚未消费的 MSG_WIN。
  ///
  /// AI 服务端常在关连接前的最后一个 TCP 段里才发结果：stage 流
  /// （不经过泵）已瞬时跳 RoomDuelEnded → RoomNotJoined，而 MSG_WIN
  /// 还在泵里排队，duelResult 尚未写入。房间页的断连出口判定
  /// （shouldHoldForDuelResult / shouldPromptDisconnect）必须把这个
  /// 「已在途中」的结果算上，否则正常结算被误判成意外断连。
  bool _hasPendingWin = false;

  /// 泵队列中是否有待消费的 MSG_WIN（见 [_hasPendingWin]）。
  bool get hasPendingWin => _hasPendingWin;

  /// 房间页请求压住消息消费的总闸。
  ///
  /// 与 [MessagePump.paused] 是两层：泵上的暂停可以为了「断连收尾」被临时
  /// 打开（[flushPendingMessages]），总闸不会——它代表「入场演出还没给画面」。
  bool _consumptionGated = false;

  /// 是否正压着消息（房间页兜底判定 / 测试 / 诊断观测用）。
  ///
  /// 写成方法而非 getter：`avoid_public_notifier_properties` 只约束属性，
  /// 不约束方法，不必为一个只读标志放宽整个 Notifier 的 lint。
  bool isConsumptionGated() => _consumptionGated;

  /// 连泵带音效一起压住 / 放开（见同名的公开方法）。
  void _applyGate() {
    final pump = _pump;
    if (pump == null) return;
    if (_consumptionGated) {
      if (!pump.paused) {
        pump.paused = true;
        console.log(
          'router: message consumption paused (pending=${pump.pendingCount})',
        );
      }
      return;
    }
    if (pump.paused) {
      pump.paused = false;
      pump.resume();
      console.log(
        'router: message consumption resumed (pending=${pump.pendingCount})',
      );
    }
  }

  /// 断连结算收尾：把泵里排队的消息同步静音消费完（含 MSG_WIN），
  /// 终局状态（duelResult 等）立即落位，结算弹窗不用等节奏泵排空，
  /// 也不播断连后的「鬼魂动画」。
  ///
  /// 先解除暂停再清场：连接已经断了，入场演出不可能再播完，
  /// 此时 `flushSilent` 如果因为 paused 直接返回，MSG_WIN 会永远留在
  /// 队列里 —— duelResult 不落位，结算页不出现，退出导航也拿不到结果。
  ///
  /// 闸门（[_consumptionGated]）还压着时，清场只落状态不出声：消费入口
  /// 会转成静默，随后立刻把暂停补回去——画面还在入场，声音得等它。
  void flushPendingMessages() {
    final pump = _pump;
    if (pump == null) return;
    final gated = _consumptionGated;
    pump.paused = false;
    pump.flushSilent();
    if (gated) {
      // flushSilent 连定时器一起取消了；paused 的 setter 会从空闲态自动
      // 补一拍，让排空链在暂停期间继续空转（见 MessagePump.paused）。
      // 注意不能调 resume()：它在 _paused 为 true 时直接返回。
      pump.paused = true;
    }
  }

  /// 只读场地事实（board 子状态）：卡名反查 / 确认高亮只碰各区卡密与
  /// 手牌，不涉及 LP / 计时 / 表现事件，因此只订阅 board 这一路。
  DuelBoardState get _board => ref.read(duelBoardProvider);

  /// 只读 status 事实（status 子状态）：胜负结果是 status 字段。
  DuelStatusState get _status => ref.read(duelStatusProvider);

  /// 各子 notifier：只写自己那部分字段的 handler 直接落在对应子 notifier，
  /// 跨 provider 的复合消息交给本编排层按顺序分发。
  DuelBoardNotifier get _boardN => ref.read(duelBoardProvider.notifier);

  /// 只读攻击会话状态与对应 notifier（攻击演出生命周期独立于 board）。
  DuelAttackState get _attack => ref.read(duelAttackProvider);
  DuelAttackNotifier get _attackN => ref.read(duelAttackProvider.notifier);

  /// 卡信息加载/缓存另立 provider。
  DuelCardInfoNotifier get _cardInfoN =>
      ref.read(duelCardInfoProvider.notifier);

  DuelStatusNotifier get _statusN => ref.read(duelStatusProvider.notifier);

  DuelLpNotifier get _lpN => ref.read(duelLpProvider.notifier);

  /// 洗切动效信号（纯表现 tick）：主卡组 / 额外卡组 / 手牌。
  DuelShuffleNotifier get _shuffleN => ref.read(duelShuffleProvider.notifier);

  DuelChainNotifier get _chainN => ref.read(duelChainProvider.notifier);

  DuelLogNotifier get _logN => ref.read(duelLogProvider.notifier);

  SelectNotifier get _selectN => ref.read(selectProvider.notifier);

  /// 随机判定层（抛硬币/骰子/猜拳/随机选中）。
  ///
  /// 与 [_boardN] 等同一约定：每个子层一个 getter，case 里只写动作，
  /// 不在分发逻辑里散落 ref.read(...notifier)。
  RandomEventNotifier get _randomN => ref.read(randomEventProvider.notifier);

  CardConfirmNotifier get _confirmN => ref.read(cardConfirmProvider.notifier);

  InspectorNotifier get _inspectorN => ref.read(inspectorProvider.notifier);

  /// 引擎系统文案表（MSG_HINT 的提示文本）。
  StringsService get _strings => ref.read(stringsServiceProvider);
  YgoSoundService get _sound => ref.read(ygoSoundServiceProvider);
  YgoSettingsState get _settings => ref.read(ygoSettingsProvider);
  IDuelService get _service => ref.read(duelServiceProvider);

  @override
  void build() {
    ref.onDispose(_cancelSubscriptions);
    // 运行时改设置即时生效（下一条入队/清场即按新模式）。
    ref.listen(ygoSettingsProvider, (_, next) {
      _applyReplaySettings();
      _recordingEnabled = next.recordDuels;
      if (!next.recordDuels) _recorder?.discardCurrent();
    });
  }

  void _cancelSubscriptions() {
    _recorder?.finishIncomplete();
    _recorder = null;
    _msgSub?.cancel();
    _msgSub = null;
    _pump?.dispose();
    _pump = null;
  }

  /// 在 duelService.connect 之后调用：把服务绑定到需要回包的 Notifier，
  /// 并订阅对局消息流。
  ///
  /// [phaseLabel] 把阶段枚举本地化（l10n 依赖 BuildContext，由房间页注入），
  /// 用于「xx 开始。」的战报文案；不传则跳过阶段日志。
  ///
  /// 可重入：重复调用先取消旧订阅再重建，避免同一消息被分发两次。
  void start() {
    _cancelSubscriptions();
    _isObserverDuel = false;
    _clearPendingSummon();

    _pump = MessagePump(consume: _handleServerMessage);
    _hasPendingWin = false;
    _applyReplaySettings();
    // 重建的泵默认是「未暂停」：入场演出期间（总闸还压着）被重进房间/重连
    // 时会话，必须把闸门重新落到新泵上，否则新泵不认旧闸，消息照常消费——
    // 加载页里又会出现召唤/发动的音效。
    _applyGate();
    _msgSub = _service.onServerMessage.listen(_onServerMessage);
  }

  /// 开启本地录像：采集房间握手前缀与每局从 MSG_START 起的原始消息。
  ///
  /// 由真实房间页在 [start] 后调用；回放页不调用，避免把回放再录一遍。
  void startRecording({String? roomName}) {
    _recorder?.finishIncomplete();
    _recordingEnabled = _settings.recordDuels;
    _recorder = DuelRecorder(
      store: ref.read(duelRecordingStoreProvider),
      roomName: roomName,
      // 退出房间时也会保存片段，onDispose 中不能再读取 provider。
      canRecord: () => _recordingEnabled,
    );
  }

  /// 把观战回放设置写入节奏泵：jump 仅观战局生效。
  void _applyReplaySettings() {
    _pump
      ?..speedFactor = _settings.replaySpeedFactor
      ..jumpToCurrent = _settings.spectateJumpToCurrent && _isObserverDuel;
  }

  /// 压住/放开决斗消息消费（入场演出期间用）。
  ///
  /// 为什么要压：房间页在 `connect()` 成功后立刻 `start()`，而入场演出
  /// （Seamless Loading Screen）还要放约 2.7 秒。这期间服务器已经在推
  /// `MSG_SUMMON` / `MSG_CHAINING` 等，若照常消费，玩家会**在加载页听到
  /// 对方召唤怪兽、发动卡片**——画面还停在入场，音效已经跑到对局里了。
  ///
  /// 压的方式是暂停泵而不是 `clear()`：这些消息是场地页的初始状态来源，
  /// 丢掉会导致落地时少了几只怪兽。暂停只是攒在队列里，演出结束后
  /// [resumeMessageConsumption] 按原节奏放出来。
  ///
  /// **这是一个总闸，不是一次性的泵开关**：闸门状态自己记着，`start()`
  /// 重建泵、`flushPendingMessages()` 临时开泵等路径都会按它复位（见
  /// [_applyGate]）。泵上的 paused 只是闸门的投影，别在别处直接改。
  void pauseMessageConsumption() {
    _consumptionGated = true;
    _applyGate();
  }

  /// 放开消费；若有积压，泵会接着按节奏排空。
  ///
  /// 幂等，且必须能被重复调用无副作用：正常路径（入场回调）与兜底路径
  /// （tab 已切离加载页 / 硬超时）都会调它。
  void resumeMessageConsumption() {
    _consumptionGated = false;
    _applyGate();
  }

  /// 服务器消息入口（入队前的唯一分叉）：
  /// - STOC_TIME_LIMIT 直通：计时必须实时，不进节奏泵；
  /// - MSG_START 先清残留队列：Match 局间重开时丢弃上一局排队中的消息，
  ///   防止串台（与 MSG_START 分支的清状态逻辑对齐）；
  /// - 其余一律入泵，按自适应节奏消费。
  void _onServerMessage(YgoStocMsg msg) {
    _recorder?.onMessage(msg);
    final timeLimit = msg.timeLimit;
    if (timeLimit != null) {
      _statusN.handleTimeLimit(timeLimit);
      _selectN.autoPassIfStalled(timeLimit);
      return;
    }
    final pump = _pump;
    if (pump == null) return;
    final gameMsg = msg.gameMsg;
    // MSG_WIN 入队时点留痕：节奏泵按序消费，若服务端在关连接前的
    // 最后一个 TCP 段里发了结果，日志可区分「服务端没发」与
    // 「发了但房间已退出、泵被销毁」两种断连无结算场景。
    if (gameMsg?.func == MSG_WIN) {
      _hasPendingWin = true;
      console.log(
        'router: MSG_WIN enqueued (pump pending=${pump.pendingCount})',
      );
    }
    if (gameMsg?.func == MSG_START) {
      // Match 局间重开：丢弃上一局排队中的消息，并按新局身份重估 jump。
      _isObserverDuel = switch (gameMsg!.innerMsg) {
        MsgStart m => m.isObserver,
        _ => false,
      };
      _hasPendingWin = false;
      pump.clear();
      _applyReplaySettings();
    }
    pump.enqueue(msg);
  }

  /// 泵消费入口：silent（观战「跳到当前局面」清场）时压掉音效。
  /// suppress 置位/复位在同一同步代码段内完成，无 await 交错，
  /// 不会影响共享实例上的其它音效。
  void _handleServerMessage(YgoStocMsg msg, {bool silent = false}) {
    if (msg.gameMsg?.func == MSG_WIN) _hasPendingWin = false;
    // 总闸压着时一律静默消费：状态照写（场地页落地时局面正确），
    // 但一声不吭——音效属于「已经看到画面的玩家」，闸门没开就还没看到。
    // 这条覆盖 flushPendingMessages 的抢跑路径（它为了落位结算会临时
    // 打开泵的 paused），否则断连清场的音效会漏到加载页/猜拳页上。
    if (!silent && !_consumptionGated) {
      _dispatchServerMessage(msg);
      _onMessageDispatched(msg);
      return;
    }
    _sound.suppress = true;
    try {
      _dispatchServerMessage(msg);
      _onMessageDispatched(msg);
    } finally {
      _sound.suppress = false;
    }
  }

  void _onMessageDispatched(YgoStocMsg msg) {
    if (msg.gameMsg?.func != MSG_WIN) return;
    final recorder = _recorder;
    if (recorder == null) return;
    final result = _status.duelResult;
    recorder.finishOnWin(
      didWin: result?['didWin'] as bool? ?? false,
      selfName: result?['selfName'] as String? ?? '自己',
      opponentName: result?['opponentName'] as String? ?? '对手',
      winPlayer: result?['winPlayer'] as int?,
      reason: result?['reason'] as int?,
      turnCount: _status.turnCount,
    );
  }

  /// 服务器原始消息分发：解码为对局事件后分发到对应状态。
  void _dispatchServerMessage(YgoStocMsg msg) {
    // STOC_TIME_LIMIT 不在 GameMsg 内，单独处理
    final timeLimit = msg.timeLimit;
    if (timeLimit != null) {
      _statusN.handleTimeLimit(timeLimit);
      _selectN.autoPassIfStalled(timeLimit);
      return;
    }
    final gameMsg = msg.gameMsg;
    if (gameMsg == null) {
      // 非对局消息（STOC_DUEL_END / STOC_ERROR_MSG / STOC_JOIN_GAME 等）
      // 不归本分发器：分别由房间 stage 流与房间控制器处理，静默跳过。
      return;
    }
    if (gameMsg.innerMsg == null) {
      console.log('No game message payload ${gameMsg.func}');
      return;
    }
    final innerMsg = gameMsg.innerMsg as Object;
    if (innerMsg is MsgUnimplemented) {
      console.log(
        'Ignoring unsupported event: ${gameMsg.func} (${innerMsg.data.length} bytes)',
      );
      return;
    }
    switch (gameMsg.func) {
      // 决斗生命周期 start
      case MSG_START: // 对局开始（首局或 Match 局间）
        console.log(
          'handleServerMessage: MSG_START（对局开始） innerMsg=${gameMsg.innerMsg}',
        );

        /// MSG_START（首局或 Match 局间）：事实(state)全部重置后清表现残留。
        ///
        /// 顺序：board（身份/卡组/场地及场地表现）→ status（回合/结果）→ lp（LP）
        /// → chain（连锁栈）→ 战报。先写事实再清表现，避免表现层
        /// 在新快照到达前先收到一个「空表现 + 旧事实」的中间态。
        final msg = innerMsg as MsgStart;
        _boardN.applyStart(msg);
        _attackN.clearForNewDuel();
        _inspectorN.applyStart(msg);
        _selectN.applyStart(msg);
        _shuffleN.applyStart(msg);
        _confirmN.applyStart(msg);
        _statusN.applyStart(msg);
        _lpN.applyStart(msg);
        _randomN.applyStart(msg);
        _chainN.clearForNewDuel();
        _clearPendingSummon();
        _logN.addLog('决斗开始。');
        _sound.playDuelStart();
        break;
      case MSG_WIN: // 决出胜负
        console.log(
          'handleServerMessage: MSG_WIN（决出胜负） innerMsg=${gameMsg.innerMsg}',
        );

        /// MSG_WIN：先结束攻击会话并停表（hud 计时），再落胜负结果。
        final msg = innerMsg as MsgWin;
        _statusN.cancelTimeLimitTimer();
        _attackN.end(AttackPresentationEndReason.duelEnded);
        _statusN.applyWin(msg);
        // 只有本机真正获胜时才播放胜利音效（失败/投降不播）。
        if (_status.duelResult?['didWin'] == true) {
          _sound.playDuelWin();
        }
        break;
      case MSG_NEW_TURN: // 新回合
        console.log(
          'handleServerMessage: MSG_NEW_TURN（新回合） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgNewTurn;
        _statusN.handleNewTurn(innerMsg);
        _logN.addLog('的回合。', player: msg.player, action: DuelAction.turn);
        _sound.playNewTurn();
        break;
      case MSG_NEW_PHASE: // 新阶段
        console.log(
          'handleServerMessage: MSG_NEW_PHASE（新阶段） innerMsg=${gameMsg.innerMsg}',
        );
        // 相位不再走 onDuelPhaseMessage 独立流（会超前于节奏泵中的画面），
        // 在消费到本条时同步更新：音效、阶段、战报、画面同源同节奏。
        // 阶段合法性（enableBp/enableM2/enableEp）只由服务端下发的
        // MSG_SELECT_IDLE_CMD / MSG_SELECT_BATTLE_CMD 驱动，这里不做本地推断。
        final phaseMsg = innerMsg as MsgNewPhase;
        final phase = DuelPhase.of(phaseMsg.rawPhase);
        _logN.addLog('${phase.desc} 开始。', action: DuelAction.phase);
        _statusN.setPhaseFromStream(phase);
        _sound.playNewPhase();
        break;
      case MSG_TAG_SWAP: // Tag 换人
        console.log(
          'handleServerMessage: MSG_TAG_SWAP（Tag 换人） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgTagSwap;
          _boardN.applyTagSwap(msg);
          // topCode 是「换人后公开的卡组顶」，披露语义归确认层。
          _confirmN.setDeckTop(player: msg.player, code: msg.topCode);
          // 换人：手牌重排 + 卡组顶公开 + 计数变化一起演出。
          _statusN.handleTagSwap(msg.player);
          _logN.addLog('Tag 换人。', player: msg.player);
          _logN.showNotice('Tag 换人：队友上场', kind: DuelNoticeKind.info);
        }
        break;
      case MSG_MATCH_KILL: // Match Kill 直接赢得整场 Match（三局两胜制比赛）的特殊效果，如胜利龙
        console.log(
          'handleServerMessage: MSG_MATCH_KILL（Match Kill） innerMsg=${gameMsg.innerMsg}',
        );
        final matchKillValue = (innerMsg as MsgMatchKill).value;
        _logN.showNotice(
          '比赛结束标记：$matchKillValue',
          kind: DuelNoticeKind.warning,
        );
        _statusN.handleMatchKill(matchKillValue);
        break;
      // 决斗生命周期 end
      // 卡片操作事件 start
      case MSG_DRAW: // 抽牌
        {
          console.log(
            'handleServerMessage: MSG_DRAW（抽牌） innerMsg=${gameMsg.innerMsg}',
          );

          /// MSG_DRAW：手牌/卡组计数与抽卡动画事件都归 board。
          ///
          /// 动画事件的卡密由 board 算好（对方抽卡为 0 占位，隐私边界在 board），
          /// turnCount 取自 hud。
          final msg = innerMsg as MsgDraw;
          final codes = _boardN.applyDraw(msg);
          // 抽走的可能就是公开的卡组顶：该侧顶卡信息作废。
          _confirmN.clearDeckTopFor(msg.player);
          _boardN.emitDrawAnimation(
            player: msg.player,
            codes: codes,
            // turnCount 是 hud 字段：read 取值（不 watch、不碰 notifier 的
            // protected state），编排层只在这一刻拼装参数。
            turnCount: _status.turnCount,
          );
          _logN.addLog(
            '抽了 ${msg.count} 张卡。',
            player: msg.player,
            action: DuelAction.draw,
          );
        }
        _sound.playCardDraw();
        break;
      case MSG_BECOME_TARGET: // 成为效果对象
        final msg = innerMsg as MsgBecomeTarget;
        console.log(
          'handleServerMessage: MSG_BECOME_TARGET（成为效果对象） innerMsg=${msg}',
        );
        _boardN.applyBecomeTarget(msg);
        _logN.addLog('${msg.count} 张卡成为效果对象。');
        break;
      case MSG_ATTACK: // 攻击宣言
        console.log(
          'handleServerMessage: MSG_ATTACK（攻击宣言） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = gameMsg.innerMsg as MsgAttack;
        _attackN.start(msg);
        final to = _attack.lastAttackTo;
        final attackerName = _attack.battlePresentation?.attackerName ?? '怪兽';
        final attacker = _board.fieldCards[_attack.lastAttackFrom];
        final attackCode =
            attacker != null && (attacker.position & POS_FACEUP) != 0
            ? attacker.code
            : null;
        if (to != null) {
          final defender = _board.fieldCards[to];
          final targetName =
              defender != null && (defender.position & POS_FACEUP) != 0
              ? _boardN.fieldCardName(to)
              : '里侧怪兽';
          _logN.addLog(
            '$attackerName 攻击 $targetName。',
            player: msg.attacker.controller,
            action: DuelAction.attack,
            code: attackCode,
          );
        } else {
          _logN.addLog(
            '$attackerName 发动直接攻击。',
            player: msg.attacker.controller,
            action: DuelAction.attack,
            code: attackCode,
          );
        }
        _sound.playAttack();
        break;
      case MSG_ATTACK_DISABLE: // 攻击被无效
        console.log(
          'handleServerMessage: MSG_ATTACK_DISABLE（攻击被无效） innerMsg=${gameMsg.innerMsg}',
        );
        final attackerName = _attack.battlePresentation?.attackerName;
        final attackDisabledText =
            attackerName == null || attackerName.isEmpty
            ? '此次攻击无效'
            : '$attackerName 的攻击无效';
        _logN.addLog('$attackDisabledText。', action: DuelAction.attack);
        _logN.showNotice(attackDisabledText, kind: DuelNoticeKind.warning);
        _lpN.handleDamageStepEnd();
        _attackN.end(AttackPresentationEndReason.attackDisabled);
        break;
      case MSG_BATTLE: // 战斗结算
        console.log(
          'handleServerMessage: MSG_BATTLE（战斗结算） innerMsg=${gameMsg.innerMsg}',
        );

        /// MSG_BATTLE：攻守写回 board，演出信息牌也由 board 持有。
        ///
        /// 顺序不能反：演出牌的名字/攻守是照场上（board）最新卡面算的。
        final msg = innerMsg as MsgBattle;
        _boardN.applyBattle(msg);
        console.log(
          'MSG_BATTLE: atk=${msg.attacker.controller}/${msg.attacker.location}/${msg.attacker.sequence} '
          'A=${msg.attackerAttack} D=${msg.attackerDefense} P=${msg.attackerPosition}; '
          'def=${msg.defender.controller}/${msg.defender.location}/${msg.defender.sequence} '
          'A=${msg.defenderAttack} D=${msg.defenderDefense} P=${msg.defenderPosition}; '
          'hasDefender=${msg.hasDefender}',
        );
        _attackN.updateBattle(msg);
        final presentation = _attack.battlePresentation;
        final attackerZoneKey = presentation?.attackerZoneKey;
        // 攻击方归属：由攻击方槽位的控制者解析玩家名前缀。
        final attackerController = ref
            .read(duelBoardProvider)
            .fieldCards[attackerZoneKey]
            ?.controller;
        if (msg.hasDefender) {
          _logN.addLog(
            '${presentation?.attackerName ?? '怪兽'} ${_battleValueLabel(msg.attackerAttack, msg.attackerDefense, msg.attackerPosition)} '
            'VS '
            '${presentation?.defenderName ?? '怪兽'} ${_battleValueLabel(msg.defenderAttack, msg.defenderDefense, msg.defenderPosition)}。',
            player: attackerController,
          );
        } else {
          _logN.addLog(
            '${presentation?.attackerName ?? '怪兽'} 进行直接攻击结算。',
            player: attackerController,
          );
        }
        _sound.playBattle();
        break;
      case MSG_SUMMONING: // 正在召唤
        console.log(
          'handleServerMessage: MSG_SUMMONING（正在召唤） innerMsg=${gameMsg.innerMsg}',
        );
        final summonMsg = innerMsg as MsgSummoning;
        final name = _boardN.handleSummoning(summonMsg) ?? '怪兽';
        _rememberPendingSummon(
          summonMsg.code,
          summonMsg.location,
          action: '召唤',
          name: name,
        );
        _logN.addLog(
          '召唤 $name。',
          player: summonMsg.location.controller,
          action: DuelAction.summon,
          code: summonMsg.code,
        );
        _sound.playSummon();
        break;
      case MSG_SUMMONED: // 通常召唤完成
        console.log(
          'handleServerMessage: MSG_SUMMONED（召唤完成） innerMsg=${gameMsg.innerMsg}',
        );
        _clearPendingSummon();
        _boardN.handleSummonFinished('召唤');
        break;
      case MSG_SP_SUMMONING: // 正在特殊召唤
        console.log(
          'handleServerMessage: MSG_SP_SUMMONING（正在特殊召唤） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSpSummoning;
        _boardN.handleSummonPreparing(
          msg.code,
          msg.location,
          actionLabel: '特殊召唤',
        );
        _sound.playSpecialSummon();
        final name = _cardInfoN.getCardInfo(msg.code)?.name ?? '怪兽';
        _rememberPendingSummon(
          msg.code,
          msg.location,
          action: '特殊召唤',
          name: name,
        );
        _logN.addLog(
          '特殊召唤 $name。',
          player: msg.location.controller,
          action: DuelAction.summon,
          code: msg.code,
        );
        break;
      case MSG_SP_SUMMONED: // 特殊召唤完成
        console.log(
          'handleServerMessage: MSG_SP_SUMMONED（特殊召唤完成） innerMsg=${gameMsg.innerMsg}',
        );
        _clearPendingSummon();
        _boardN.handleSummonFinished('特殊召唤');
        break;
      case MSG_FLIP_SUMMONING: // 正在反转召唤
        console.log(
          'handleServerMessage: MSG_FLIP_SUMMONING（正在反转召唤） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgFlipSummoning;
        _boardN.handleSummonPreparing(
          msg.code,
          msg.location,
          actionLabel: '反转召唤',
        );
        _sound.playFlipSummon();
        final name = _cardInfoN.getCardInfo(msg.code)?.name ?? '怪兽';
        _rememberPendingSummon(
          msg.code,
          msg.location,
          action: '反转召唤',
          name: name,
        );
        _logN.addLog(
          '反转召唤 $name。',
          player: msg.location.controller,
          action: DuelAction.summon,
          code: msg.code,
        );
        break;
      case MSG_FLIP_SUMMONED: // 反转召唤完成
        console.log(
          'handleServerMessage: MSG_FLIP_SUMMONED（反转召唤完成） innerMsg=${gameMsg.innerMsg}',
        );
        _clearPendingSummon();
        _boardN.handleSummonFinished('反转召唤');
        break;
      case MSG_POS_CHANGE: // 表示形式变更
        console.log(
          'handleServerMessage: MSG_POS_CHANGE（表示形式变更） innerMsg=${gameMsg.innerMsg}',
        );
        final card = _boardN.handlePosChange(innerMsg);
        // 卡名未知（卡密为 0 或尚未加载）时不要打出 "null 表示形式变更"。
        final posChangeName = card?.name;
        _logN.addLog(
          posChangeName == null ? '卡片表示形式变更。' : '$posChangeName 表示形式变更。',
          player: card?.controller,
        );
        _sound.playPosChange();
        break;

      case MSG_SET: // 盖放卡片
        final msg = innerMsg as MsgSet;
        console.log('handleServerMessage: MSG_SET（盖放卡片） innerMsg=${msg}');
        _logN.addLog(
          '盖放了 1 张卡。',
          player: msg.location.controller,
          action: DuelAction.setCard,
        );
        _boardN.handleSet(msg);
        _sound.playSetCard();
        break;
      case MSG_ADD_COUNTER: // 放置指示物
        console.log(
          'handleServerMessage: MSG_ADD_COUNTER（放置指示物） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgAddCounter;
          _boardN.applyCounter(msg.location, msg.counterType, msg.count);
          final name = _cardNameAt(
            msg.location.controller,
            msg.location.location,
            msg.location.sequence,
          );
          final text = '$name 放置了 ${msg.count} 个指示物';
          _logN.addLog('$text。', player: msg.location.controller);
          _logN.showNotice(text);
        }
        break;
      case MSG_REMOVE_COUNTER: // 移除指示物
        console.log(
          'handleServerMessage: MSG_REMOVE_COUNTER（移除指示物） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgRemoveCounter;
          _boardN.applyCounter(msg.location, msg.counterType, -msg.count);
          final name = _cardNameAt(
            msg.location.controller,
            msg.location.location,
            msg.location.sequence,
          );
          final text = '$name 移除了 ${msg.count} 个指示物';
          _logN.addLog('$text。', player: msg.location.controller);
          _logN.showNotice(text);
        }
        break;
      case MSG_EQUIP: // 装备关系
        console.log(
          'handleServerMessage: MSG_EQUIP（装备关系） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgEquip;
          final name = _cardNameAt(
            msg.target.controller,
            msg.target.location,
            msg.target.sequence,
          );
          _boardN.applyEquip(msg);
          _logN.addLog('装备关系更新：$name。', player: msg.target.controller);
        }
        break;
      case MSG_CARD_TARGET: // 建立取对象关系
        console.log(
          'handleServerMessage: MSG_CARD_TARGET（建立取对象关系） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgCardTarget;
          final sourceName = _cardNameAt(
            msg.source.controller,
            msg.source.location,
            msg.source.sequence,
          );
          final targetName = _cardNameAt(
            msg.target.controller,
            msg.target.location,
            msg.target.sequence,
          );
          _boardN.applyCardTarget(msg);
          _logN.addLog(
            '取对象关系：$sourceName → $targetName。',
            player: msg.source.controller,
          );
        }
        break;
      case MSG_CANCEL_TARGET: // 取消取对象
        console.log(
          'handleServerMessage: MSG_CANCEL_TARGET（取消取对象） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgCancelTarget;
          final name = _cardNameAt(
            msg.target.controller,
            msg.target.location,
            msg.target.sequence,
          );
          _boardN.applyCancelTarget(msg);
          _logN.addLog('取消取对象：$name。');
        }
        break;
      case MSG_FIELD_DISABLED: // 区域禁用状态更新
        {
          console.log(
            'handleServerMessage: MSG_FIELD_DISABLED（区域禁用状态更新） innerMsg=${gameMsg.innerMsg}',
          );
          final msg = innerMsg as MsgFieldDisabled;
          _boardN.applyFieldDisabled(msg);
        }
        break;
      case MSG_UPDATE_DATA: // 批量区域数据更新
        console.log(
          'handleServerMessage: MSG_UPDATE_DATA（批量区域数据更新） innerMsg=${gameMsg.innerMsg}',
        );
        _boardN.applyUpdateData(innerMsg as MsgUpdateData);
        break;
      case MSG_UPDATE_CARD: // 单卡数据更新
        console.log(
          'handleServerMessage: MSG_UPDATE_CARD（单卡数据更新） innerMsg=${gameMsg.innerMsg}',
        );
        _boardN.applyUpdateCard(innerMsg as MsgUpdateCard);
        break;
      case MSG_RELOAD_FIELD: // 整场快照重建
        console.log(
          'handleServerMessage: MSG_RELOAD_FIELD（整场快照重建） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgReloadField;
        final lp = _boardN.applyReloadField(msg);
        _confirmN.clearDeckTops();
        // 快照里没有该侧时传 null，hud 侧保持现有 LP（与旧的「缺失即保留」一致）。
        _lpN.applyReloadLp(selfLp: lp.selfLp, opponentLp: lp.opponentLp);
        break;
      case MSG_SWAP: // 场上交换（位置变化由后续 MOVE 体现）
        console.log(
          'handleServerMessage: MSG_SWAP（场上交换（位置变化由后续 MOVE 体现）） innerMsg=${gameMsg.innerMsg}',
        );
        _logN.addLog('场上卡片交换位置。');
        _boardN.emitSwap();
        break;
      case MSG_SWAP_GRAVE_DECK: // 墓地/卡组交换
        console.log(
          'handleServerMessage: MSG_SWAP_GRAVE_DECK（墓地/卡组交换） innerMsg=${gameMsg.innerMsg}',
        );
        _logN.addLog('墓地与卡组交换。');
        _boardN.emitSwapGraveDeck((innerMsg as MsgSwapGraveDeck).player);
        break;

      case MSG_MOVE: // 卡片移动
        console.log(
          'handleServerMessage: MSG_MOVE（卡片移动） innerMsg=${gameMsg.innerMsg}',
        );

        /// MSG_MOVE：场地/区域事实全部由 board 一次合成，随后补抽卡动画。
        ///
        /// 对方「卡组→手牌」走抽卡动画管线（board 返回展示方），其余移动已在
        /// board 内生成 CardMoveEvent，抽卡动画事件也由 board 补发。
        final msg = innerMsg as MsgMove;
        final drawPlayer = _boardN.applyMove(msg);
        // 参战攻击方/守方离开原怪兽区时立即结束攻击演出会话。
        _attackN.onCardMoved(msg);

        // 召唤/特殊召唤/反转召唤在完成前离场：视为召唤被无效。
        final movedFromKey = zoneKeyOf(
          msg.from.controller,
          msg.from.location,
          msg.from.sequence,
        );
        final pendingSummonKey = _pendingSummonKey;
        if (pendingSummonKey != null &&
            pendingSummonKey == movedFromKey &&
            !msg.toField) {
          final summonText =
              '${_pendingSummonAction ?? '召唤'}无效：${_pendingSummonName ?? '怪兽'}';
          _logN.addLog(
            '$summonText。',
            player: msg.to.controller,
            action: DuelAction.summon,
            code: msg.code > 0 ? msg.code : null,
          );
          _logN.showNotice(summonText, kind: DuelNoticeKind.warning);
          _boardN.cancelPendingSummon();
          _clearPendingSummon();
        }

        // 破坏/解放/素材/丢弃/代价/返回等离场原因统一走 reason 位掩码。
        final isDestroyed = msg.isDestroyed;
        if (!msg.to.isOverlay) {
          final eventCode = msg.code > 0
              ? msg.code
              : (_board.cardMoveEvent?.code ?? 0);
          final name = eventCode > 0
              ? (_cardInfoN.getCardInfo(eventCode)?.name ?? '卡片')
              : '卡片';
          final description = describeDuelCardMove(
            name: name,
            reason: msg.reason,
            toLocation: msg.to.location,
            toPosition: msg.to.position,
          );
          final hasMoveReason = msg.hasNotableMoveReason;
          final isPublicDestination =
              msg.to.location == CARD_ZONE_GRAVE ||
              (msg.to.location == CARD_ZONE_REMOVED &&
                  (msg.to.position & POS_FACEUP) != 0);
          if (description != null &&
              (isDestroyed ||
                  hasMoveReason ||
                  (msg.code > 0 && isPublicDestination))) {
            _logN.addLog(
              '$description。',
              player: msg.to.controller,
              action: DuelAction.move,
              code: msg.code > 0 ? msg.code : null,
            );
            if (isDestroyed) {
              _logN.showNotice(description, kind: DuelNoticeKind.warning);
            }
          }
        }
        if ((msg.from.location & CARD_ZONE_DECK) != 0) {
          // 卡组顶被移走：顶卡信息失效（披露层负责）。
          _confirmN.clearDeckTopFor(msg.from.controller);
        }
        if (drawPlayer != null) {
          _boardN.emitDrawAnimation(
            player: drawPlayer,
            codes: const [0],
            turnCount: _status.turnCount,
          );
        }
        // 仅真正的破坏才播破坏音效（以前每条 MSG_MOVE 都播）。
        if (isDestroyed) {
          _sound.playCardDestroy();
        }
        break;
      case MSG_SIBYL_NAME: // 神托/回放昵称
        console.log(
          'handleServerMessage: MSG_SIBYL_NAME（神托/回放昵称） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgSibylName;
          _boardN.emitSibylName(self: msg.name0, opp: msg.name1);
        }
        break;
      // 卡片操作事件 start

      case MSG_AI_NAME: // AI 名称
        final aiName = (innerMsg as MsgAiName).name;
        _boardN.emitAiName(aiName);
        break;

      // lp 变化 start
      case MSG_DAMAGE_STEP_START: // 伤害步骤开始
        final msg = innerMsg as MsgDamageStepStart;
        console.log(
          'handleServerMessage: MSG_DAMAGE_STEP_START（伤害步骤开始） innerMsg=${msg}',
        );
        _lpN.handleDamageStepStart();
        _sound.playDamageStep();
        break;
      case MSG_DAMAGE: // 受到伤害
        console.log(
          'handleServerMessage: MSG_DAMAGE（受到伤害） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgDamage;
        _logN.addLog(
          '受到 ${msg.value} 点伤害。',
          player: msg.player,
          action: DuelAction.lp,
          amount: -msg.value,
        );
        _lpN.handleDamage(innerMsg);
        _sound.playDamage();
        break;
      case MSG_DAMAGE_STEP_END: // 伤害步骤结束
        final msg = innerMsg as MsgDamageStepEnd;
        console.log(
          'handleServerMessage: MSG_DAMAGE_STEP_END（伤害步骤结束） innerMsg=${msg}',
        );
        _lpN.handleDamageStepEnd();
        _attackN.end(AttackPresentationEndReason.battleFinished);
        break;
      case MSG_RECOVER: // 生命回复
        console.log(
          'handleServerMessage: MSG_RECOVER（生命回复） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgRecover;
        _logN.addLog(
          '回复了 ${msg.value} 点生命值。',
          player: msg.player,
          action: DuelAction.lp,
          amount: msg.value,
        );
        _lpN.handleRecover(innerMsg);
        _sound.playRecover();
        break;
      case MSG_LP_UPDATE: // 生命值同步
        console.log(
          'handleServerMessage: MSG_LP_UPDATE（生命值同步） innerMsg=${gameMsg.innerMsg}',
        );
        _lpN.handleLpUpdate(innerMsg);
        break;
      case MSG_PAY_LP_COST: // 支付生命值费用
        console.log(
          'handleServerMessage: MSG_PAY_LP_COST（支付生命值费用） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgPayLpCost;
        _logN.addLog(
          '支付了 ${msg.value} 点生命值。',
          player: msg.player,
          action: DuelAction.lp,
          amount: -msg.value,
        );
        _lpN.handlePayLife(innerMsg);
        _sound.playDamage();
        break;
      // lp 变化 end
      case MSG_RETRY: // 操作无效需重试
        console.log(
          'handleServerMessage: MSG_RETRY（操作无效需重试） innerMsg=${gameMsg.innerMsg}',
        );
        // 被拒绝的选择窗口要重开（宣言卡名等），否则窗口已被 respond* 清空、
        // 服务端仍在等待重试，对局会卡死。
        _selectN.handleRetry();
        break;

      // 洗切卡牌  start
      case MSG_SHUFFLE_DECK: // 洗切卡组
        console.log(
          'handleServerMessage: MSG_SHUFFLE_DECK（洗切卡组） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgShuffleDeck;
        _logN.addLog('洗切了卡组。', player: msg.player);
        _shuffleN.applyDeckShuffle(
          msg.player,
          myController: _board.myController,
        );
        _confirmN.clearDeckTopFor(msg.player);
        _sound.playShuffleDeck();
        break;
      case MSG_SHUFFLE_HAND: // 洗切手牌
        console.log(
          'handleServerMessage: MSG_SHUFFLE_HAND（洗切手牌） innerMsg=${gameMsg.innerMsg}',
        );
        MsgShuffleHand msg = innerMsg as MsgShuffleHand;
        // 手牌内容归 board（事实），洗切状态与抖动信号归 shuffle。
        _boardN.applyShuffleHand(msg);
        _shuffleN.applyHandShuffle(msg.player);
        break;
      case MSG_SHUFFLE_EXTRA: // 洗额外卡组
        console.log(
          'handleServerMessage: MSG_SHUFFLE_EXTRA（洗额外卡组） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgShuffleExtra;
        _logN.addLog('洗切了额外卡组（${msg.count} 张）。', player: msg.player);
        _shuffleN.applyExtraShuffle(
          msg.player,
          myController: _board.myController,
        );
        break;
      case MSG_SHUFFLE_SET_CARD: // 盖卡洗切
        console.log(
          'handleServerMessage: MSG_SHUFFLE_SET_CARD（盖卡洗切） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgShuffleSetCard;
        // 协议不变量：count 必须等于「交换前卡位 + 叠放素材位」各侧的卡位数。
        // 不一致说明这条消息的部署/解析有问题，先把差异打出来再按实际卡位处理。
        final expected = msg.fromLocations.length + msg.overlayLocations.length;
        if (msg.count * 2 != expected) {
          console.log(
            'MSG_SHUFFLE_SET_CARD 卡位数与 count 不一致：'
            'count=${msg.count} from=${msg.fromLocations.length} '
            'overlay=${msg.overlayLocations.length}',
          );
        }
        // 内容与换位信号（哪些盖卡换了位置、属于哪个区域）归洗切层。
        _shuffleN.applySetCardShuffle(msg);
        // count 是「洗了几张」，直接进战报。
        _logN.addLog('盖放卡片被洗切（${msg.count} 张）。');
        break;
      // 洗切卡牌  end
      // 确认弹窗事件  start
      case MSG_REVERSE_DECK: // 卡组翻转
        final msg = gameMsg.innerMsg as MsgReverseDeck;
        console.log(
          'handleServerMessage: MSG_REVERSE_DECK（卡组翻转） innerMsg=${msg}',
        );
        // 翻开展示 = 一次卡片披露：内容与动效归确认层，战报归 router。
        _confirmN.handleReverseDeck(msg);
        _logN.addLog('翻转展示了卡组中的 ${msg.count} 张卡。', player: msg.player);
        _logN.showNotice('卡组翻开展示 ${msg.count} 张');
        break;
      case MSG_DECK_TOP: // 卡组顶变化
        console.log(
          'handleServerMessage: MSG_DECK_TOP（卡组顶变化） innerMsg=${gameMsg.innerMsg}',
        );
        // 卡组顶被公开 = 一次卡片披露：状态与动效归确认层，战报归 router。
        final deckTopMsg = innerMsg as MsgDeckTop;
        _confirmN.handleDeckTop(deckTopMsg);
        final deckTopName = _cardInfoN.getCardInfo(deckTopMsg.code)?.name;
        if (deckTopName != null && deckTopName.isNotEmpty) {
          _logN.addLog('卡组顶变为 $deckTopName。', player: deckTopMsg.player);
          _logN.showNotice('卡组顶：$deckTopName');
        }
        break;
      case MSG_CONFIRM_CARDS: // 确认展示的卡片
        console.log(
          'handleServerMessage: MSG_CONFIRM_CARDS（确认展示的卡片） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgConfirmCards;
        _logN.addLog(
          '确认了 ${_confirmZoneLabel(gameMsg.func)} 的 ${msg.count} 张卡。',
          player: msg.player,
        );
        _confirmN.handleConfirmCards(gameMsg.func, msg);
        break;
      case MSG_CONFIRM_DECKTOP: // 确认卡组顶部
        console.log(
          'handleServerMessage: MSG_CONFIRM_DECKTOP（确认卡组顶部） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgConfirmCards;
        _logN.addLog(
          '确认了 ${_confirmZoneLabel(gameMsg.func)} 的 ${msg.count} 张卡。',
          player: msg.player,
        );
        _confirmN.handleConfirmCards(gameMsg.func, msg);
        break;
      case MSG_CONFIRM_EXTRATOP: // 确认额外卡组顶部
        console.log(
          'handleServerMessage: MSG_CONFIRM_EXTRATOP（确认额外卡组顶部） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgConfirmCards;
        _logN.addLog(
          '确认了 ${_confirmZoneLabel(gameMsg.func)} 的 ${msg.count} 张卡。',
          player: msg.player,
        );
        _confirmN.handleConfirmCards(gameMsg.func, msg);
        break;
      // 确认弹窗事件  end
      // 选择事件  start
      case MSG_SELECT_IDLE_CMD: // 空闲指令（召唤/盖放/结束回合等）
        console.log(
          'handleServerMessage: MSG_SELECT_IDLE_CMD（空闲指令（召唤/盖放/结束回合等）） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectIdleCmd;
        // 进入新的选择阶段时结束残留的攻击会话（如攻击怪兽被反射镜力等
        // 效果破坏/中断，没有 MSG_BATTLE 结算）。对手的指令题面同样意味着
        // 阶段已推进，故这步表现收尾放在归属判断之前。
        _attackN.end(AttackPresentationEndReason.interrupted);
        // 归属判断已下沉到 select 层（applyIdleCmd 自己核对 myController）。
        _selectN.applyIdleCmd(msg);
        break;
      case MSG_SELECT_BATTLE_CMD: // 战斗指令（攻击/进 M2/结束回合等）
        console.log(
          'handleServerMessage: MSG_SELECT_BATTLE_CMD（战斗指令（攻击/进 M2/结束回合等）） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectBattleCmd;
        // 进入新的战斗指令选择时，若前一击未进入伤害计算（如怪兽在伤害
        // 计算前被效果破坏，无 MSG_BATTLE 结算），则结束残留的攻击会话。
        _attackN.end(AttackPresentationEndReason.interrupted);
        // 归属判断已下沉到 select 层（applyBattleCmd 自己核对 myController）。
        _selectN.applyBattleCmd(msg);
        break;
      case MSG_SELECT_CARD: // 选择卡片
        console.log(
          'handleServerMessage: MSG_SELECT_CARD（选择卡片） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectCard;
        // 归属判断放在调用处：对手（本地 AI 房）的题面根本不进选择层。
        _selectN.applySelectCard(
          msg,
          // 区域卡密是 board 的事实，选择层不持有 board，按需注入。
          zoneCodesOf: _board.zoneCodeListFor,
        );
        break;
      case MSG_SELECT_CHAIN: // 选择要连锁的卡
        console.log(
          'handleServerMessage: MSG_SELECT_CHAIN（选择要连锁的卡） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectChain;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectChain(msg);
        break;
      case MSG_SELECT_EFFECTYN: // 是否发动效果
        console.log(
          'handleServerMessage: MSG_SELECT_EFFECTYN（是否发动效果） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectEffectYn;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectEffectYn(msg);
        break;
      case MSG_SELECT_YES_NO: // 是否执行
        console.log(
          'handleServerMessage: MSG_SELECT_YES_NO（是否执行） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectYesNo;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectYesNo(msg);
        break;
      case MSG_SELECT_PLACE: // 选择放置位置
        console.log(
          'handleServerMessage: MSG_SELECT_PLACE（选择放置位置） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectPlace;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectPlace(msg);
        break;
      case MSG_SELECT_POSITION: // 选择表示形式
        console.log(
          'handleServerMessage: MSG_SELECT_POSITION（选择表示形式） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectPosition;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectPosition(msg);
        break;
      case MSG_SELECT_TRIBUTE: // 选择解放怪兽
        console.log(
          'handleServerMessage: MSG_SELECT_TRIBUTE（选择解放怪兽） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectTribute;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectTribute(msg);
        break;
      case MSG_SELECT_COUNTER: // 选择移除指示物
        console.log(
          'handleServerMessage: MSG_SELECT_COUNTER（选择移除指示物） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectCounter;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectCounter(msg);
        break;
      case MSG_SELECT_SUM: // 按等级合计选择
        console.log(
          'handleServerMessage: MSG_SELECT_SUM（按等级合计选择） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectSum;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectSum(msg);
        break;
      case MSG_SORT_CARD: // 卡排序
        console.log(
          'handleServerMessage: MSG_SORT_CARD（卡排序） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSortCard;
        // 归属判断已下沉到 select 层。
        _selectN.applySortCard(msg);
        break;
      case MSG_SELECT_OPTION: // 选择选项
        console.log(
          'handleServerMessage: MSG_SELECT_OPTION（选择选项） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectOption;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectOption(msg);
        break;
      case MSG_ANNOUNCE_CARD: // 宣言卡名
        console.log(
          'handleServerMessage: MSG_ANNOUNCE_CARD（宣言卡名） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgAnnounceCard;
        // 归属判断已下沉到 select 层。
        _selectN.applyAnnounceCard(msg);
        break;
      case MSG_ANNOUNCE_NUMBER: // 宣言数值
        console.log(
          'handleServerMessage: MSG_ANNOUNCE_NUMBER（宣言数值） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgAnnounceNumber;
        // 归属判断已下沉到 select 层。
        _selectN.applyAnnounceNumber(msg);
        break;
      case MSG_ANNOUNCE_ATTRIB: // 宣言属性
        console.log(
          'handleServerMessage: MSG_ANNOUNCE_ATTRIB（宣言属性） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgAnnounceAttrib;
        // 归属判断已下沉到 select 层。
        _selectN.applyAnnounceAttrib(msg);
        break;
      case MSG_ANNOUNCE_RACE: // 宣言种族
        console.log(
          'handleServerMessage: MSG_ANNOUNCE_RACE（宣言种族） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgAnnounceRace;
        // 归属判断已下沉到 select 层。
        _selectN.applyAnnounceRace(msg);
        break;
      case MSG_SELECT_UNSELECT_CARD: // 解除选择
        console.log(
          'handleServerMessage: MSG_SELECT_UNSELECT_CARD（解除选择） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectUnselectCard;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectUnselectCard(msg);
        break;
      case MSG_SELECT_DISFIELD: // 选择禁用区域
        console.log(
          'handleServerMessage: MSG_SELECT_DISFIELD（选择禁用区域） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgSelectDisfield;
        // 归属判断已下沉到 select 层。
        _selectN.applySelectDisfield(msg);
        break;
      // 选择事件  end

      case MSG_TOSS_COIN: // 抛硬币
        console.log('handleServerMessage: MSG_TOSS_COIN（抛硬币）');
        final msg = innerMsg as MsgTossCoin;
        final results = msg.results.map((r) => r == 1 ? '正面' : '反面').join('、');
        _logN.addLog('抛硬币：$results。', player: msg.player);
        _sound.playCoinToss();
        _randomN.showCoin(msg);
        break;
      case MSG_TOSS_DICE: // 掷骰子
        console.log('handleServerMessage: MSG_TOSS_DICE（掷骰子）');
        final msg = innerMsg as MsgTossDice;
        _logN.addLog('掷骰子：${msg.results.join('、')}。', player: msg.player);
        _sound.playDice();
        _randomN.showDice(msg);
        break;

      // ── 局内猜拳 / 只展示提醒（之前 Unhandled 的 22 条） ──
      case MSG_ROCK_PAPER_SCISSORS: // 局内猜拳出题
        console.log(
          'handleServerMessage: MSG_ROCK_PAPER_SCISSORS（局内猜拳出题） innerMsg=${gameMsg.innerMsg}',
        );
        {
          // 归属判断已下沉到随机层（showRpsChallenge 自己核对 myController）。
          final rps = innerMsg as MsgRockPaperScissors;
          _randomN.showRpsChallenge(rps.player);
        }
        break;
      case MSG_HAND_RES: // 局内猜拳结果
        console.log(
          'handleServerMessage: MSG_HAND_RES（局内猜拳结果） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final res = innerMsg as MsgHandRes;
          _logN.addLog(
            '猜拳结果：${handLabelOf(res.result1)} vs ${handLabelOf(res.result2)}。',
          );
          // 结果揭示交给随机层播一次性动画；这里不再额外发 toast——
          // 同一条结果由 overlay 展示，重复发会同时出现两层面板。
          _randomN.showRpsReveal(mine: res.result1, theirs: res.result2);
        }
        break;
      case MSG_RANDOM_SELECTED: // 随机选中
        console.log(
          'handleServerMessage: MSG_RANDOM_SELECTED（随机选中） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgRandomSelected;
          _logN.addLog('随机选中了 ${msg.count} 张卡。', player: msg.player);
          // 展示交给随机判定层：与抛硬币/骰子共用一段揭示动画与同一个 tick，
          // 不再在这里单独拼一条 toast。
          _randomN.showRandomSelected(msg);
        }
        break;

      case MSG_CHAINING: // 连锁发动
        console.log(
          'handleServerMessage: MSG_CHAINING（连锁发动） innerMsg=${gameMsg.innerMsg}',
        );
        _chainN.setChainSealed(false);
        final chainMsg = innerMsg as MsgChaining;
        // 卡名缓存可能尚未命中：异步补齐，连锁栈面板随卡信息版本刷新卡名。
        unawaited(_cardInfoN.ensureCardInfo(chainMsg.code));
        final name = _chainN.applyChaining(chainMsg);
        _logN.addLog(
          '连锁 ${ref.read(duelChainProvider).chains.length} · 发动 $name。',
          player: chainMsg.location.controller,
          action: DuelAction.chain,
          code: chainMsg.code,
        );
        // 连锁发动额外给一条顶部提醒：战报行容易被日志抽屉淹没，3D 场地
        // 上也只有卡角标 CLn，玩家常以为「点了没反应」。
        _logN.showNotice('连锁发动：$name');
        _sound.playChain();
        break;
      case MSG_CHAINED: // 连锁入链
        console.log(
          'handleServerMessage: MSG_CHAINED（连锁入链） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgChained;
        _chainN.handleChained(msg);
        break;
      case MSG_CHAIN_SOLVING: // 连锁结算中
        console.log(
          'handleServerMessage: MSG_CHAIN_SOLVING（连锁结算中） innerMsg=${gameMsg.innerMsg}',
        );
        _chainN.setChainSealed(true);
        final solvingMsg = innerMsg as MsgChainSolving;
        _chainN.handleChainSolving(solvingMsg);
        final solvingIndex = solvingMsg.chainIndex - 1;
        final links = ref.read(duelChainProvider).chains;
        final solvingLink = solvingIndex >= 0 && solvingIndex < links.length
            ? links[solvingIndex]
            : null;
        final solvingName = _chainLinkName(solvingMsg.chainIndex);
        if (solvingLink != null && _isChainLinkNotResolved(solvingLink)) {
          // 永续/场地/装备魔法·陷阱在结算前离场：效果不处理（区别于无效）。
          _chainN.markNotResolved(solvingIndex);
          final text = '连锁 ${solvingMsg.chainIndex} 效果不处理：$solvingName';
          _logN.addLog(
            '$text。',
            action: DuelAction.chain,
            player: solvingLink.controller,
            code: solvingLink.code,
          );
          _logN.showNotice(text, kind: DuelNoticeKind.warning);
        } else {
          // 逆解逐环推进：提醒现在处理的是哪一环、哪张卡，配合连锁栈面板的
          // 「结算中」高亮，不再只剩一条没有进度的 CL 角标。
          _logN.showNotice(
            '处理连锁 ${solvingMsg.chainIndex}：$solvingName',
          );
        }
        break;
      case MSG_CHAIN_SOLVED: // 连锁结算完成
        console.log(
          'handleServerMessage: MSG_CHAIN_SOLVED（连锁结算完成） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgChainSolved;
        _chainN.handleChainSolved(msg);
        break;
      case MSG_CHAIN_NEGATED: // 连锁被无效
        console.log(
          'handleServerMessage: MSG_CHAIN_NEGATED（连锁被无效） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgChainNegated;
          // 引擎的 chaincount 从 1 起（current_chain[chaincount - 1]）。
          _chainN.negateChain(msg.chainIndex - 1);
          // 区分失败种类：MSG_CHAIN_NEGATED = 发动被无效（不进入处理），
          // MSG_CHAIN_DISABLED = 效果被无效（仍占连锁位但处理无效）。
          final text =
              '连锁 ${msg.chainIndex} 发动被无效：${_chainLinkName(msg.chainIndex)}';
          final links = ref.read(duelChainProvider).chains;
          final link = msg.chainIndex > 0 && msg.chainIndex <= links.length
              ? links[msg.chainIndex - 1]
              : null;
          _logN.addLog(
            '$text。',
            action: DuelAction.chain,
            player: link?.controller,
            code: link?.code,
          );
          _logN.showNotice(text, kind: DuelNoticeKind.danger);
          unawaited(_sound.playChainNegated());
        }
        break;
      case MSG_CHAIN_DISABLED: // 连锁效果被无效
        console.log(
          'handleServerMessage: MSG_CHAIN_DISABLED（连锁效果被无效） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgChainDisabled;
          _chainN.negateChain(msg.chainIndex - 1, disabled: true);
          final text =
              '连锁 ${msg.chainIndex} 效果被无效：${_chainLinkName(msg.chainIndex)}';
          final links = ref.read(duelChainProvider).chains;
          final link = msg.chainIndex > 0 && msg.chainIndex <= links.length
              ? links[msg.chainIndex - 1]
              : null;
          _logN.addLog(
            '$text。',
            action: DuelAction.chain,
            player: link?.controller,
            code: link?.code,
          );
          _logN.showNotice(text, kind: DuelNoticeKind.danger);
          unawaited(_sound.playChainDisabled());
        }
        break;
      case MSG_CHAIN_END: // 连锁结束
        console.log(
          'handleServerMessage: MSG_CHAIN_END（连锁结束） innerMsg=${gameMsg.innerMsg}',
        );
        final hadChain = ref.read(duelChainProvider).chains.isNotEmpty;
        _selectN.clearChainOrder();
        _chainN.handleChainEnd(innerMsg);
        // 连锁结束复位封印标志，避免残留 true 影响后续连锁叠层的显示判断。
        _chainN.setChainSealed(false);
        if (hadChain) {
          _logN.showNotice('连锁处理结束', kind: DuelNoticeKind.success);
        }
        break;
      case MSG_MISSED_EFFECT: // 错过时点
        console.log(
          'handleServerMessage: MSG_MISSED_EFFECT（错过时点） innerMsg=${gameMsg.innerMsg}',
        );
        {
          final msg = innerMsg as MsgMissedEffect;
          final name = _cardInfoN.getCardInfo(msg.code)?.name ?? '卡片';
          _logN.addLog('$name 错过时点。', player: msg.player);
          _logN.showNotice('$name 错过时点', kind: DuelNoticeKind.warning);
        }
        break;
      case MSG_WAITING: //等待对手操作
        console.log(
          'handleServerMessage: MSG_WAITING（等待对手操作） innerMsg=${gameMsg.innerMsg}',
        );
        break;
      case MSG_HINT: // 引擎提示
        final hintMsg = innerMsg as MsgHint;
        var hintTxt = _strings.systemString(hintMsg.hintData);
        final code = cardCodeFromDescriptionValue(hintMsg.hintData);
        console.log(
          'handleServerMessage: MSG_HINT（引擎提示） innerMsg=$hintTxt ${hintMsg.hintType} ${hintMsg.hintPlayer}',
        );
        if (code != null && code >= 1000000) {
          unawaited(_cardInfoN.ensureCardInfo(code));
        }
        // 只保留已选择的效果分支，询问和等待提示不属于决斗操作。
        if (hintMsg.hintType == MsgHintType.optionSelected &&
            hintTxt != null &&
            hintTxt.isNotEmpty) {
          _logN.addLog(hintTxt, player: hintMsg.hintPlayer);
        }
        // 选择提示文案（selectMessage）在 MSG_SELECT_* 之前下发，缓存到
        // 选择窗口，供提示条/弹窗标题显示（如「请选择攻击对象」）。
        if (hintMsg.hintType == MsgHintType.selectMessage) {
          _selectN.setSelectHint(hintTxt);
          // 召唤/放置前的 selectMessage 提示的 hintData 实为待放置卡码
          // （如连接召唤百头龙前下发 44097050），缓存供 MSG_SELECT_PLACE
          // 自动选位识别连接怪兽、优先放入额外怪兽区；非卡码则清空残留。
          _selectN.setPendingPlaceCardCode(code);
        }
        break;
      case MSG_SHOW_HINT: // 引擎提示文本
        console.log(
          'handleServerMessage: MSG_SHOW_HINT（引擎提示文本） innerMsg=${gameMsg.innerMsg}',
        );
        final msg = innerMsg as MsgShowHint;
        if (msg.message.isNotEmpty) {
          _logN.showNotice(msg.message);
        }
        break;
      case MSG_CARD_HINT: // 卡片级 hint：内部描述状态，不弹窗
        console.log(
          'handleServerMessage: MSG_CARD_HINT（卡片级 hint：内部描述状态，不弹窗） innerMsg=${gameMsg.innerMsg}',
        );
        break;
      case MSG_PLAYER_HINT: // 玩家级 hint：内部描述状态，不弹窗
        console.log(
          'handleServerMessage: MSG_PLAYER_HINT（玩家级 hint：内部描述状态，不弹窗） innerMsg=${gameMsg.innerMsg}',
        );
        break;
      default: // 未处理的对局事件
        console.log('Unhandled  event: ${gameMsg.func}');
    }
  }

  /// 记录「召唤中」的槽位：收到对应的 *_SUMMONED 才视为完成，
  /// 在此之前该槽位卡离场则判定为召唤被无效。
  void _rememberPendingSummon(
    int code,
    CardLocation location, {
    required String action,
    required String name,
  }) {
    _pendingSummonKey = zoneKeyOf(
      location.controller,
      location.location,
      location.sequence,
    );
    _pendingSummonName = name;
    _pendingSummonAction = action;
  }

  void _clearPendingSummon() {
    _pendingSummonKey = null;
    _pendingSummonName = null;
    _pendingSummonAction = null;
  }

  /// 永续/场地/装备魔法·陷阱在自身结算前离场：该环效果不处理。
  ///
  /// 发动无效/效果无效已由 MSG_CHAIN_NEGATED / MSG_CHAIN_DISABLED 单独标记，
  /// 这里只识别「未被无效、但卡已不在场上」这一类。
  bool _isChainLinkNotResolved(ChainLink link) {
    if (link.negated || link.disabled) return false;
    if (!isFieldCardLocation(link.zone)) return false;
    final info = _cardInfoN.getCardInfo(link.code);
    if (info == null) return false;
    final mustStayOnField =
        (info.isSpell || info.isTrap) &&
        (info.isContinuous || info.isField || info.isEquip);
    if (!mustStayOnField) return false;
    final key = _board.fieldCardKey(link.controller, link.zone, link.sequence);
    return !_board.fieldCards.containsKey(key);
  }

  /// 连锁链上第 [chainCount] 环（1 起）的卡名；越界/未知退回「卡片 #code」。
  String _chainLinkName(int chainCount) {
    final chains = ref.read(duelChainProvider).chains;
    final index = chainCount - 1;
    if (index < 0 || index >= chains.length) return '卡片';
    final code = chains[index].code;
    return _cardInfoN.getCardInfo(code)?.name ?? '卡片 #$code';
  }

  /// MSG_CONFIRM_* 的展示归属文案（只用于战报）。
  String _confirmZoneLabel(int func) => switch (func) {
    MSG_CONFIRM_DECKTOP => '卡组顶部卡片',
    MSG_CONFIRM_EXTRATOP => '额外卡组顶部卡片',
    _ => '卡片',
  };

  /// 指示物/装备等消息只带位置：卡密反查归 board（[DuelBoardNotifier.cardCodeAt]），
  /// 这里只把卡密翻成卡名。
  String _cardNameAt(int controller, int location, int sequence) {
    final code = _boardN.cardCodeAt(controller, location, sequence);
    if (code <= 0) return '卡片';
    return _cardInfoN.getCardInfo(code)?.name ?? '卡片';
  }

  String _battleValueLabel(int attack, int defense, int? position) {
    final isDefense = position != null && (position & 0x0c) != 0;
    return isDefense ? 'DEF $defense' : 'ATK $attack';
  }
}
