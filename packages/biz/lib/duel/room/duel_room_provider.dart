import 'package:resource_data/env_config.dart';
import 'package:biz/util/deck_display_order.dart';
import 'dart:async';
import 'package:applog/console.dart' as console;
import 'dart:math';

import 'package:biz/service_providers.dart';
import 'package:biz/card_image_loader.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:account_mycard/mycard_account_provider.dart';
import 'package:resource_data/ygo_data.dart';
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

import 'package:biz/util/ygo_data_util.dart';
import 'package:duelink/duelink.dart' hide CardInfo;

import '../field/duel_board_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../states/duel_room_state.dart';

part 'duel_room_provider.g.dart';

/// 是否额外卡组类型（融合 / 同调 / 超量 / 连接）。
///
/// 换备规则的核心判定：这类卡只能在「额外卡组 ↔ 副卡组」之间移动，
/// 普通卡只能在「主卡组 ↔ 副卡组」之间移动。协议层面放宽成任意移动会被
/// 服务端按 `error_type=2 副卡组错误` 整包驳回。
bool _isExtraDeckType(CardInfo card) =>
    card.isFusion || card.isSynchro || card.isXyz || card.isLink;

/// 房间级连接生命周期钩子：房间 ProviderScope 销毁时兜底断开 socket。
///
/// 应用级单例 duelService 的连接不随房间页面回收，若不主动断开，
/// 系统返回等方式离开房间后服务器会一直保留座位。房间页需在本 scope 内
/// `ref.watch` 本 provider 使其创建，scope 销毁即触发 onDispose。
/// [IDuelService.disconnect] 幂等，与 duel_room_exit.dart 中显式的
/// disconnect 重复调用是安全的。
@Riverpod(keepAlive: true)
void roomConnectionLifetime(Ref ref) {
  // Riverpod 3 禁止在 onDispose 等生命周期回调里使用 ref（read 会断言
  // _debugCallbackStack == 0）；duelService 是应用级单例，提前捕获即可。
  final duelService = ref.read(duelServiceProvider);
  ref.onDispose(() {
    unawaited(duelService.disconnect());
  });
}

/// 决斗房间控制器（Riverpod 版 DuelRoomStore）。
///
/// 与 Provider 版的差异：
/// - 不再持有 BuildContext：导航由页面 `ref.listen(stage)` 负责，
///   准备失败的提示通过 [toggleReady] 的返回值交给页面弹 SnackBar。
/// - 流订阅从 `bind(context)` 改为 [start]（由页面在 connect 完成后调用），
///   取消逻辑收敛在 `ref.onDispose`。
///
/// keepAlive: true 保持手写 NotifierProvider 语义；房间隔离由房间
/// ProviderScope 的 overrideWith 提供。
@Riverpod(keepAlive: true)
class DuelRoomNotifier extends _$DuelRoomNotifier {
  IDuelService get _duelService => ref.read(duelServiceProvider);
  YgoDataService get _dataService => ref.read(dataServiceProvider);
  final Random random = Random();
  StreamSubscription<RoomStage>? _roomStageSub;
  StreamSubscription<YgoStocMsg>? _msgSub;

  /// 自动猜拳延时器：手动出拳或退出房间时必须取消，
  /// 否则玩家已手动出拳后定时器仍会再自动出一次拳。
  Timer? _autoHandTimer;
  Timer? _autoTurnTimer;
  bool _disposed = false;

  /// 已自动校验过的「房间禁限表 hash + 是否检查 + 卡组名」，避免同房重复校验。
  String? _autoValidatedKey;

  /// 猜拳结果（RoomHandResult）的最短展示时长。
  ///
  /// 结果面板完全由服务器下一条消息驱动退出：AI 房/低延迟网络下
  /// HAND_RESULT → SELECT_TP/MSG_START 只有几毫秒，「我方 X vs 对方 Y」
  /// 一闪而过。这里对紧随其后的启动流程阶段做最短停留兜底。
  static const Duration handResultMinDisplay = Duration(milliseconds: 2000);

  /// RoomHandResult 开始展示的时刻（最短停留的锚点）。
  DateTime? _handResultShownAt;

  /// 被最短停留拦下的后继阶段（只保留最新一个：
  /// 如 RoomStartDuel 随后会被 RoomInDuel 取代）。
  RoomStage? _heldAfterHandResult;

  /// 最短停留到期定时器。
  Timer? _handResultHoldTimer;

  /// 是否已进入离开房间流程（backHome 去重用）。
  bool _leaving = false;

  /// 是否已进入离开流程。
  ///
  /// 供离房兜底导航（leaveRoomAfterNotJoined）判断「是否已有主动退出
  /// 在跑」：已标记则只补导航、不重复音效/断开。
  bool get isLeaving => _leaving;

  /// 标记进入离开流程；已标记则返回 false，
  /// 防止 disconnect 触发的 RoomNotJoined 再次走一遍退出流程。
  bool markLeaving() {
    if (_leaving) return false;
    _leaving = true;
    return true;
  }

  @override
  DuelRoomState build() {
    void orderChanged() {
      if (!_disposed) loadDecks();
    }

    DeckDisplayOrder.changed.addListener(orderChanged);
    ref.onDispose(() => DeckDisplayOrder.changed.removeListener(orderChanged));
    ref.onDispose(() {
      _disposed = true;
      _roomStageSub?.cancel();
      _msgSub?.cancel();
      _autoHandTimer?.cancel();
      _autoTurnTimer?.cancel();
      _handResultHoldTimer?.cancel();
    });
    loadDecks();
    // 触发全局设置加载；自动猜拳/先后手开关统一由 ygoSettingsProvider 持有。
    ref.read(ygoSettingsProvider);
    return const DuelRoomState();
  }

  /// 设置自动猜拳开关。
  ///
  /// 返回是否被接受：已准备时禁止变更（返回 false），
  /// 页面据此决定是否播放提示音，避免被拒绝的操作也响音。
  Future<bool> setAutoHandEnabled(bool value) async {
    if (state.isSelfReady && value != ref.read(ygoSettingsProvider).autoHand) {
      return false;
    }
    ref.read(ygoSettingsProvider.notifier).setAutoHand(value);
    return true;
  }

  /// 设置自动随机先后手开关。语义同 [setAutoHandEnabled]。
  Future<bool> setAutoTurnOrderEnabled(bool value) async {
    if (state.isSelfReady &&
        value != ref.read(ygoSettingsProvider).autoTurnOrder) {
      return false;
    }
    ref.read(ygoSettingsProvider.notifier).setAutoTurnOrder(value);
    return true;
  }

  void sendHand(HandType hand) {
    console.log('Sending hand result: $hand');
    // 手动出拳后取消自动出拳定时器，避免重复出拳。
    _autoHandTimer?.cancel();
    _autoHandTimer = null;
    state = state.copyWith(
      stage: RoomSelectingHand(),
      myHandResult: hand.value,
    );
    _duelService.chooseHand(hand);
  }

  void sendTp(bool first) {
    _autoTurnTimer?.cancel();
    _autoTurnTimer = null;
    console.log('Sending TP result: ${first ? 'first' : 'second'}');
    // 不做乐观状态更新：先后攻由服务器裁决（AI 可能覆盖选择，如
    // SIMPLE_AI 强制人类先攻）。提前设置 stage/isFirstTurn 会导致：
    //  1. DuelFieldPage 在乐观 RoomInDuel 上提前挂载，弹出取到错误值的提示；
    //  2. 紧接着服务器下发 RoomStartDuel（与 RoomInDuel 平级）使页面卸载，
    //     再下发 RoomInDuel(first:...) 又重挂，导致先后攻提示重复出现。
    // 故仅发送选择，stage/isFirstTurn 均由服务器下发的 RoomInDuel 驱动。
    _duelService.chooseTurnOrder(first);
  }

  void kickPlayer(int pos) {
    _duelService.kickPlayer(pos);
  }

  void becomeObserver() {
    _duelService.becomeObserver();
  }

  void becomeDuelist() {
    _duelService.becomeDuelist();
  }

  void startDuel() {
    _duelService.startDuel();
  }

  Future<void>? _loadDecksFuture;

  /// 加载等待房可选卡组；并发调用复用同一个请求，避免重复读取内置/云卡组。
  Future<void> loadDecks() {
    final pending = _loadDecksFuture;
    if (pending != null) return pending;
    final future = _loadDecks();
    _loadDecksFuture = future;
    return future.whenComplete(() {
      if (identical(_loadDecksFuture, future)) {
        _loadDecksFuture = null;
      }
    });
  }

  Future<void> _loadDecks() async {
    try {
      final all = await _dataService.loadDeckList();
      if (_disposed) return;
      final decks = await _composeWaitingRoomDecks(all);
      if (_disposed) return;
      console.log(
        'Loaded ${decks.length} decks: ${decks.map((d) => d.deckName).join(', ')}',
      );
      // 所选卡组可能已被删除/改名（例如云端卡组在其它端移除），回退到第一项。
      final previous = state.selectedDeckName;
      final keepPrevious = decks.any((d) => d.deckName == previous);
      state = state.copyWith(
        availableDecks: decks,
        selectedDeckName: keepPrevious
            ? previous
            : (decks.isEmpty ? null : decks.first.deckName),
      );
      // 等候室拿到当前所选卡组后即预热卡图；决斗中首次出现的卡直接命中缓存。
      DeckInfo? selected;
      for (final deck in decks) {
        if (deck.deckName == state.selectedDeckName) {
          selected = deck;
          break;
        }
      }
      if (selected != null) {
        _preloadCardCodes([
          for (final card in selected.mainDeck) card.code,
          for (final card in selected.extraDeck) card.code,
          for (final card in selected.sideDeck) card.code,
        ]);
      }
      // 房间选项已就绪时（如重新加载卡组列表/从编辑页返回），补做自动校验。
      unawaited(_autoValidateSelectedDeck());
    } catch (e) {
      if (_disposed) return;
      state = state.copyWith(errorMessage: '卡组列表加载失败: $e');
    }
  }

  /// 等待房可选卡组 = 本地自建卡组 + 当前账号的云卡组。
  ///
  /// 玩家已有本地或云卡组时，等待房只能从这两类里选（不再提供内置卡组）；
  /// 两者都为空（如游客且尚未创建卡组）才回退到完整列表（含内置卡组）。
  Future<List<DeckInfo>> _composeWaitingRoomDecks(List<DeckInfo> all) async {
    final decks = <DeckInfo>[...all.where((d) => !d.isBuiltin)];
    final cloud = await _fetchCloudDecks();
    if (cloud.isNotEmpty) {
      final names = decks.map((d) => d.deckName).toSet();
      for (final deck in cloud) {
        // 与本地卡组重名时追加「（云端）」后缀，保证下拉选项 value 唯一。
        var name = deck.deckName;
        if (names.contains(name)) {
          name = '${deck.deckName}（云端）';
          var index = 2;
          while (names.contains(name)) {
            name = '${deck.deckName}（云端$index）';
            index++;
          }
        }
        names.add(name);
        decks.add(deck.copyWith(deckName: name));
      }
    }
    final order = await DeckDisplayOrder.load();
    final sorted = DeckDisplayOrder.sort(
      decks.isEmpty ? all : decks,
      order,
      (d) => d.cloudDeckId == null ? d.deckName : 'cloud:${d.cloudDeckId}',
    );
    return sorted;
  }

  /// 拉取当前登录账号的云卡组；未登录或请求失败时返回空列表。
  Future<List<DeckInfo>> _fetchCloudDecks() async {
    try {
      await ref.read(myCardAccountProvider.notifier).ensureLoaded();
      final account = ref.read(myCardAccountProvider);
      if (account == null || account.token.isEmpty) return const [];
      final api = DeckApiClient();
      try {
        final remote = await api.fetchUserDecks(
          userId: account.id,
          token: account.token,
        );
        return [
          for (final deck in remote) deck.toDeckInfo(cloudDeckId: deck.deckId),
        ];
      } finally {
        api.dispose();
      }
    } catch (e) {
      console.log('Cloud decks load failed: $e');
      return const [];
    }
  }

  /// 选择指定卡组并执行禁限卡表校验。
  ///
  /// 返回 `(deck: 加载结果, error: 失败原因)`：
  /// - 成功时 deck 非空、error 为 null；
  /// - 校验失败/卡组为空/加载失败时 deck 为 null、error 为真实原因，
  ///   供 [toggleReady] 等调用方直接展示（不再吞成「卡组为空或加载失败」）。
  ///
  /// 每个 await 之后都检查 [_disposed]，避免房间 scope 销毁后继续写 state。
  Future<({ResolvedDeck? deck, String? error})> selectDeck(
    String? deckName,
  ) async {
    if (deckName == null) {
      return (deck: null, error: '未选择卡组');
    }
    // 清空上一卡组的校验结果：加载/校验是异步的，期间 UI 不应继续
    // 展示属于旧卡组的结果。
    state = state.copyWith(
      selectedDeckName: deckName,
      invalidationDeckResult: null,
      invalidationCardCount: null,
    );
    DeckInfo? deckInfo;
    final listed = state.availableDecks
        .where((d) => d.deckName == deckName)
        .firstOrNull;
    if (listed != null && listed.isCloud) {
      deckInfo = listed;
      if (deckInfo.mainDeck.isEmpty) {
        // 同步列表可能只有摘要：按 cloudDeckId 拉取完整卡表。
        try {
          final api = DeckApiClient();
          try {
            final detail = await api.fetchDeckDetail(deckInfo.cloudDeckId!);
            deckInfo = detail.toDeckInfo(
              deckName: deckName,
              cloudDeckId: detail.deckId,
            );
          } finally {
            api.dispose();
          }
        } catch (e) {
          return (deck: null, error: '云卡组加载失败: $e');
        }
      }
    } else {
      try {
        deckInfo = await _dataService.loadDeck(deckName);
      } catch (e) {
        return (deck: null, error: '卡组加载失败: $e');
      }
    }
    if (_disposed) return (deck: null, error: null);
    console.log('loadDeck: $deckName -> $deckInfo');
    if (deckInfo == null || deckInfo.mainDeck.isEmpty) {
      return (deck: null, error: '卡组为空或不存在');
    }
    final main = await _resolveCards(deckInfo.mainDeck);
    if (_disposed) return (deck: null, error: null);
    final extra = await _resolveCards(deckInfo.extraDeck);
    if (_disposed) return (deck: null, error: null);
    final side = await _resolveCards(deckInfo.sideDeck);
    if (_disposed) return (deck: null, error: null);
    if (state.selectedDeckName == deckName) {
      // 切卡组/校验前就开始预热（含准备按钮触发的重新校验）。
      _preloadCardCodes([
        for (final card in main) card.code,
        for (final card in extra) card.code,
        for (final card in side) card.code,
      ]);
    }

    // ── 禁限卡表校验 ──
    final legality = await _validateDeckLegality(main, extra, side);
    if (_disposed) return (deck: null, error: null);
    // 竞态防护：校验往返期间玩家可能已切到别的卡组，后返回的旧请求
    // 不得覆盖新选择的校验结果（旧结果直接丢弃，新选择的请求会写入）。
    if (state.selectedDeckName != deckName) {
      return (deck: null, error: null);
    }
    final result = legality?.errors;
    state = state.copyWith(
      invalidationDeckResult: result,
      invalidationCardCount: legality?.invalidCards,
    );
    if (result != null && result.isNotEmpty) {
      return (deck: null, error: '卡组不合规: ${result.first}');
    }
    return (deck: (main: main, extra: extra, side: side), error: null);
  }

  void _preloadCardCodes(Iterable<int> codes) {
    final valid = <int>{};
    for (final code in codes) {
      if (code > 0) valid.add(code);
    }
    if (valid.isEmpty) return;
    unawaited(
      CardImageLoader.I.preload(
        valid,
        targetWidth: CardImageLoader.fieldDecodeWidth,
      ),
    );
  }

  /// 对任意卡组构成执行与 [selectDeck] 相同的禁限卡表校验。
  ///
  /// 返回违规项列表与不合规张数；空列表 = 通过；null = 未做本地校验（房间
  /// 未开启卡组检查、资料缺失或禁限表加载异常），此时由服务器在提交卡组时
  /// 兜底校验。禁限表是否可用由 `validateDeck` 内部判断。
  ///
  /// 换备确认（[confirmSiding]）复用本方法：换备只交换卡位，
  /// 不改变全卡池总量，合法性与提交时一致；此校验兜底禁限表在局间
  /// 变化等极端情况。
  Future<({List<String> errors, int invalidCards})?> _validateDeckLegality(
    List<CardInfo> main,
    List<CardInfo> extra,
    List<CardInfo> side,
  ) async {
    final options = state.roomOptions;
    if (options == null || options.noCheckDeck) return null;
    try {
      return _dataService.validateDeck(main, extra, side, options.lfTableHash);
    } catch (e) {
      // 禁限卡表未加载/加载失败时无法本地校验：跳过本地校验，
      // 由服务器在提交卡组时兜底校验。
      console.log('Deck validation skipped (banlist unavailable): $e');
      return null;
    }
  }

  /// 重新拉取与启动预加载相同的禁限表，不切换卡组、不自动准备。
  ///
  /// 先查正式环境卡表；仍找不到时再拉取 408 环境专用卡表。
  Future<bool> downloadRoomBanlist(int hash) async {
    final found = await _ensureRoomBanlist(hash);
    if (!found) {
      console.log('Room banlist hash not found: $hash');
      return false;
    }
    if (_disposed || state.roomOptions?.lfTableHash != hash) return true;
    final deck = state.selectedDeckName;
    if (deck != null && state.roomOptions?.noCheckDeck == false) {
      await selectDeck(deck);
    }
    return true;
  }

  /// 确保指定 hash 的卡表已缓存：正式环境 → 408 环境。
  Future<bool> _ensureRoomBanlist(int hash) async {
    if (hash == 0) return true;
    if (_safeGetLfTable(hash) != null) return true;
    final production = await _dataService
        .fetchBanlists(EnvConfig.production)
        .timeout(const Duration(seconds: 15));
    if (production.containsKey(hash)) return true;
    final env408 = await _dataService
        .fetchBanlists(EnvConfig.env408)
        .timeout(const Duration(seconds: 15));
    return env408.containsKey(hash);
  }

  LfTable? _safeGetLfTable(int hash) {
    try {
      return _dataService.getLfTable(hash);
    } catch (_) {
      return null;
    }
  }

  /// 进入等待大厅/卡组列表就绪后自动校验一次当前卡组。
  ///
  /// 只刷新校验结果，不提交卡组、不自动准备；同一房间表与卡组只跑一次。
  Future<void> _autoValidateSelectedDeck() async {
    final options = state.roomOptions;
    final deckName = state.selectedDeckName;
    if (options == null || deckName == null) return;
    final key = '${options.lfTableHash}|${options.noCheckDeck}|$deckName';
    if (_autoValidatedKey == key) return;
    _autoValidatedKey = key;
    if (options.noCheckDeck) {
      if (state.invalidationDeckResult != null) {
        state = state.copyWith(
          invalidationDeckResult: null,
          invalidationCardCount: null,
        );
      }
      return;
    }
    if (options.lfTableHash != 0 &&
        _safeGetLfTable(options.lfTableHash) == null) {
      try {
        final found = await _ensureRoomBanlist(options.lfTableHash);
        if (_disposed || !found) return;
      } catch (e) {
        console.log('Auto deck validation skipped (banlist unavailable): $e');
        return;
      }
    }
    if (_disposed ||
        state.selectedDeckName != deckName ||
        state.roomOptions?.lfTableHash != options.lfTableHash) {
      return;
    }
    await selectDeck(deckName);
  }

  Future<void> refreshSelectedDeckValidation() async {
    await loadDecks();
    await selectDeck(state.selectedDeckName);
  }

  /// 准备按钮入口：未准备时提交卡组并 ready，已准备时取消 ready。
  ///
  /// 返回 null 表示已正常提交/取消；返回非空字符串表示校验失败原因，
  /// 由调用方（页面）负责展示。
  ///
  /// 每次都重新走 [selectDeck] 校验（不再提前拦截上一次的
  /// invalidationDeckResult）：玩家在编辑器修复卡组后旧的失败结果
  /// 不应继续阻止准备，而新的校验失败会报告真实原因。
  Future<String?> toggleReady() async {
    if (state.isSelfReady) {
      _duelService.unready();
      return null;
    }
    final selection = await selectDeck(state.selectedDeckName);
    if (_disposed) return null;
    if (selection.error != null) {
      return selection.error;
    }
    final deck = selection.deck;
    // deck==null 且 error==null：selectDeck 因房间销毁或选择已过期而
    // 放弃（玩家在等待期间切换了卡组），本次准备静默取消。
    if (deck == null) return null;
    if (deck.main.isEmpty) {
      return '卡组为空或加载失败';
    }
    final mainCodes = deck.main.map((c) => c.code).toList();
    final extraCodes = deck.extra.map((c) => c.code).toList();
    final sideCodes = deck.side.map((c) => c.code).toList();
    final mainBytes = deckToBytes(mainCodes);
    final extraBytes = deckToBytes(extraCodes);
    final sideBytes = deckToBytes(sideCodes);
    // 一次性命令式调用（非订阅）：经 container.read 避免登记依赖。
    // 若用 ref.read，room→field 依赖会与 field build() watch room 构成环，
    // Riverpod 3.0 的循环依赖检测会抛 CircularDependencyError。
    ref.container
        .read(duelBoardProvider.notifier)
        .setKnownSelfExtraDeckCodes(extraCodes);
    // match 模式下副卡组随首次提交一并上送，作为局间换备的卡池。
    _duelService.submitDeck(mainBytes, extraBytes, sideBytes);
    // 开局前给我方卡图预热一个短暂的收尾窗口（正常在等候室已加载完，
    // 已命中时立即返回；最多等 2 秒，避免图源故障拖住准备按钮）。
    await CardImageLoader.I
        .preload([
          ...mainCodes,
          ...extraCodes,
          ...sideCodes,
        ], targetWidth: CardImageLoader.fieldDecodeWidth)
        .timeout(const Duration(seconds: 2), onTimeout: () {});
    if (_disposed) return null;
    // 记录提交的卡组构成：match 模式换备的数量基准。
    state = state.copyWith(
      submittedDeck: (main: mainCodes, extra: extraCodes, side: sideCodes),
    );
    _duelService.ready();
    return null;
  }

  /// 展示服务器 `STOC_ERROR_MSG` 错误。
  ///
  /// 枚举解析与文案模板统一由 duelink 的 [StocErrorMsg.describe] 提供；
  /// 卡组错误会优先使用已缓存的卡名，未缓存时回退为卡号。
  void setError(StocErrorMsg error) {
    state = state.copyWith(
      errorMessage: error.describe(
        cardName: (code) => _dataService.getCardCached(code)?.name,
      ),
    );
  }

  /// 直接设置错误文案（连接失败等非服务器错误），
  /// 与服务器错误共用 errorMessage 渠道，由页面 SnackBar 展示。
  /// 记录房间名（等待室顶栏展示）。
  void setRoomName(String? name) {
    if (name == null || name.isEmpty) return;
    if (state.roomName == name) return;
    state = state.copyWith(roomName: name);
  }

  /// 记录房间邀码（建房/进房链路带入，用于等待室邀请入口）。
  void setRoomId(String? id) {
    if (id == null || id.isEmpty) return;
    if (state.roomId == id) return;
    state = state.copyWith(roomId: id);
  }

  void setErrorText(String message) {
    state = state.copyWith(errorMessage: message);
  }

  /// 累计一局的 match 比分（换备页 / 场地页 / 结算页的比分来源）。
  ///
  /// **幂等**：同一份 `duelResult` 实例只累加一次。调用方是对
  /// `duelResult` 的监听，而重建、热重载、换备往返都可能让它重复到达；
  /// 不做幂等就会把 1:0 数成 2:0。
  ///
  /// 平局（[isDraw]）只增加 [DuelRoomState.matchDraws]，不给任何一方加胜场
  /// ——BO3 里平局不结束比赛，服务端会重开一局。
  ///
  /// 返回是否真的累加了（重复调用返回 false，便于调用方跳过后续副作用）。
  bool recordMatchResult({
    required bool didWin,
    required bool isDraw,
    Object? result,
  }) {
    if (result != null && identical(_lastScoredResult, result)) return false;
    if (isDraw) {
      state = state.copyWith(matchDraws: state.matchDraws + 1);
    } else if (didWin) {
      state = state.copyWith(myMatchWins: state.myMatchWins + 1);
    } else {
      state = state.copyWith(opponentMatchWins: state.opponentMatchWins + 1);
    }
    if (result != null) _lastScoredResult = result;
    return true;
  }

  /// 已计过分的 `duelResult` 实例（见 [recordMatchResult] 的幂等说明）。
  Object? _lastScoredResult;

  /// 断线重连：用同一服务器地址与房间口令重新连接并重新进房。
  ///
  /// ygopro 没有会话 token（STOC_JOIN_GAME 也不下发 gameId），所以这是
  /// 「用同一口令重新进房」：233 的 AI 房会新开一局，大厅房若服务端还
  /// 保留座位则原座位回归。失败时抛 [StateError]，由调用方决定是否退房。
  Future<void> reconnect() async {
    final service = _duelService;
    if (service is! BaseDuelService || !service.canRejoin) {
      throw StateError('无法重连：缺少服务器地址或房间口令');
    }
    await service.rejoin();
  }

  Future<void> waitForLobbyRecovery() async {
    if (_disposed || state.stage is! RoomDisconnected) return;
    await _duelService.onRoomStageChange
        .firstWhere((stage) => stage is! RoomDisconnected)
        .timeout(const Duration(seconds: 6));
  }

  void clearError() {
    state = state.copyWith(errorMessage: null);
  }

  /// 开始订阅房间消息。必须在 `duelService.connect()` 完成后调用，
  /// 否则订阅会被路由到默认 WebSocket 服务。
  void start() {
    _msgSub = _duelService.onServerMessage.listen((msg) {
      if (msg.errorMsg != null) {
        setError(msg.errorMsg!);
      }
    });
    _roomStageSub = _duelService.onRoomStageChange.listen((roomStage) {
      // 猜拳结果最短停留：不足 handResultMinDisplay 时拦下后继阶段。
      if (_holdAfterHandResult(roomStage)) return;
      _applyRoomStage(roomStage);
    });
  }

  /// 猜拳结果（RoomHandResult）的最短停留闸门。
  ///
  /// 当前处于 RoomHandResult 且展示不足 [handResultMinDisplay] 时，
  /// 拦下紧随其后的启动流程阶段（平局重猜 RoomSelectingHand /
  /// 选先后攻 RoomSelectingTurn / 对局开始 RoomStartDuel / RoomInDuel），
  /// 到期后再应用，让玩家看清猜拳结果。返回 true 表示已拦下。
  ///
  /// 停留时长锚定结果开始展示的时刻，多条后继消息到达不重置定时器，
  /// 只保留最新的后继阶段（RoomStartDuel 会被随后的 RoomInDuel 取代）。
  bool _holdAfterHandResult(RoomStage next) {
    final shownAt = _handResultShownAt;
    if (state.stage is! RoomHandResult || shownAt == null) return false;
    final isFollowUp =
        next is RoomSelectingHand ||
        next is RoomSelectingTurn ||
        next is RoomStartDuel ||
        next is RoomInDuel;
    if (!isFollowUp) return false;
    final remain = handResultMinDisplay - DateTime.now().difference(shownAt);
    if (remain <= Duration.zero) return false;
    _heldAfterHandResult = next;
    _handResultHoldTimer ??= Timer(remain, () {
      _handResultHoldTimer = null;
      final held = _heldAfterHandResult;
      _heldAfterHandResult = null;
      // 停留期间阶段已被其他消息打断（断线/离房等）时丢弃后继阶段。
      if (_disposed || held == null || state.stage is! RoomHandResult) return;
      _applyRoomStage(held);
    });
    return true;
  }

  /// 应用服务器下发的房间阶段（含各阶段的副作用）。
  ///
  /// 导航（RoomNotJoined → 回首页）由页面 ref.listen(stage) 负责，
  /// 控制器只维护状态。
  void _applyRoomStage(RoomStage roomStage) {
    // 猜拳结果开始展示：记录锚点时刻。玩家列表刷新等原因导致的
    // 同阶段重发不重置锚点，避免停留被无限延长。
    if (roomStage is RoomHandResult && state.stage is! RoomHandResult) {
      _handResultShownAt = DateTime.now();
    }
    // 阶段被非启动流程消息打断（断线/错误/离房等）：
    // 丢弃被拦下的后继阶段，避免过期阶段在停留到期后复活。
    if (roomStage is! RoomHandResult &&
        roomStage is! RoomSelectingHand &&
        roomStage is! RoomSelectingTurn &&
        roomStage is! RoomStartDuel &&
        roomStage is! RoomInDuel) {
      _handResultHoldTimer?.cancel();
      _handResultHoldTimer = null;
      _heldAfterHandResult = null;
    }
    var next = state.copyWith(
      players: roomStage.players,
      observerCount: roomStage.observerCount,
      stage: roomStage,
    );
    // 离开换备阶段时清理换备编辑状态（进入由下方 case 初始化）。
    if (roomStage is! RoomSideDecking &&
        (state.sidingDeck != null ||
            state.sidingBaseline != null ||
            state.sidingSnapshot != null ||
            state.sidingSubmitted ||
            state.sidingInitFailed ||
            state.sidingStartedAt != null)) {
      next = next.copyWith(
        sidingDeck: null,
        sidingBaseline: null,
        sidingSnapshot: null,
        sidingSubmitted: false,
        sidingInitFailed: false,
        sidingStartedAt: null,
      );
    }
    var autoValidateDeck = false;
    switch (roomStage) {
      case RoomNotJoined():
        break;
      case RoomJoined():
        break;
      case RoomInLobby():
        next = next.copyWith(
          selfType: roomStage.selfType,
          isHost: roomStage.isHost,
          roomOptions: roomStage.options,
        );
        autoValidateDeck = true;
        // 自动加入决斗：双方准备后由房主自动 startDuel。
        if (next.isHost && next.isAllReady) {
          console.log('Auto duel enabled and all ready, starting duel...');
          _duelService.startDuel();
        }
        break;
      case RoomSelectingHand():
        // 平局会重新进入猜拳：清掉上一局的出拳结果，否则 UI 认为
        // 「已出拳」而禁用按钮，双方会一直卡在等待对方出拳。
        next = next.copyWith(myHandResult: null, opponentHandResult: null);
        // 倒计时结束自动出拳：开关打开时提前到 700ms，否则按界面倒计时 5s。
        // 定时器由 _autoHandTimer 持有：手动出拳（sendHand）与 scope 销毁时
        // 都会取消，避免过期回调重复出拳。
        _autoHandTimer?.cancel();
        _autoHandTimer = Timer(
          ref.read(ygoSettingsProvider).autoHand
              ? const Duration(milliseconds: 700)
              : const Duration(seconds: 5),
          () {
            _autoHandTimer = null;
            if (_disposed || state.myHandResult != null) return;
            final hands = HandType.values
                .where((hand) => hand != HandType.unknown)
                .toList();
            sendHand(hands[random.nextInt(hands.length)]);
          },
        );
        break;
      case RoomHandResult():
        next = next.copyWith(
          myHandResult: roomStage.myHand,
          opponentHandResult: roomStage.opponentHand,
        );
        break;
      case RoomSelectingTurn():
        // 上一局的先攻结果必须在这里清空。
        //
        // [isFirstTurn] 只在 RoomInDuel 时被服务器下发（见下方分支），
        // 全生命周期没有别处会把它置回 null。match 模式第二局重新进入
        // 猜拳 → 选先后攻时，它还是上一局的旧值（非 null），
        // 界面据此判定「已经有人选了」→ 两个按钮永久禁用、文案卡在
        // 「等待对手选择先后攻」。清空后由服务器随 MSG_START 重新下发。
        next = next.copyWith(isFirstTurn: null);
        // 开关打开立即随机；否则按界面倒计时 10 秒兜底自动选。
        _autoTurnTimer?.cancel();
        if (ref.read(ygoSettingsProvider).autoTurnOrder) {
          sendTp(random.nextBool());
        } else {
          _autoTurnTimer = Timer(const Duration(seconds: 10), () {
            _autoTurnTimer = null;
            if (_disposed || state.isFirstTurn != null) return;
            sendTp(random.nextBool());
          });
        }
        break;
      case RoomInDuel():
        next = next.copyWith(
          myHandResult: 0,
          opponentHandResult: 0,
          isFirstTurn: roomStage.isFirstTurn,
        );
        break;
      case RoomDuelEnded():
        break;
      case RoomSideDecking():
        // 同阶段的座位、观战人数和提交回执仅更新状态，保留当前草稿和计时。
        if (state.stage is RoomSideDecking) {
          if (roomStage.submissionAccepted) {
            next = next.copyWith(sidingSubmitted: true);
          }
          break;
        }
        // match 模式局间换备：初始化换备编辑状态（异步解析卡信息）。
        // 起始时刻用于换备页的本地倒计时（服务端不下发时限，但等太久
        // 会被服务端断开 socket，需要给玩家一个剩余时间参考）。
        next = next.copyWith(sidingStartedAt: DateTime.now());
        if (next.selfType.isDuelist) unawaited(_enterSideDecking());
        break;

      case RoomDisconnected():
        // 断线：取消自动操作定时器——连接已死，自动出拳/自动选先后攻
        // 只会往一个不存在的 socket 写数据，还会污染重连后的新一局。
        _autoHandTimer?.cancel();
        _autoHandTimer = null;
        _autoTurnTimer?.cancel();
        _autoTurnTimer = null;
        break;
      case RoomError():
        setErrorText('房间错误：${roomStage.message}');
        break;
      default:
        break;
    }
    state = next;
    if (autoValidateDeck) unawaited(_autoValidateSelectedDeck());
  }

  // ─── 换备（match 模式局间换 Side Deck）───────────────

  /// 进入换备阶段：初始化换备编辑状态。
  ///
  /// 优先以最近一次提交的卡组构成（[DuelRoomState.submittedDeck]）为基准；
  /// 没有提交记录时回退到当前所选卡组的构成（走 [selectDeck]，
  /// 含同一套禁限校验）。解析完成后才写入 state，期间 UI 显示加载态。
  Future<void> _enterSideDecking() async {
    ResolvedDeck? comp;
    final submitted = state.submittedDeck;
    if (submitted != null) {
      comp = await _resolveDeckCodes(
        submitted.main,
        submitted.extra,
        submitted.side,
      );
    } else {
      final selection = await selectDeck(state.selectedDeckName);
      comp = selection.deck;
    }
    if (_disposed) return;
    // 阶段可能已前进（如服务器快速下发下一局 DUEL_START），
    // 仅在仍处于换备阶段时写入。
    if (state.stage is! RoomSideDecking) return;
    if (comp == null) {
      state = state.copyWith(errorMessage: '换备数据初始化失败', sidingInitFailed: true);
      return;
    }
    final baseline = (
      main: [...comp.main],
      extra: [...comp.extra],
      side: [...comp.side],
    );
    state = state.copyWith(
      sidingDeck: (
        main: [...comp.main],
        extra: [...comp.extra],
        side: [...comp.side],
      ),
      sidingBaseline: baseline,
      sidingSnapshot: null,
      sidingSubmitted: false,
      sidingInitFailed: false,
    );
  }

  /// 重试换备数据初始化（[DuelRoomState.sidingInitFailed] 后由 UI 调用）。
  ///
  /// 仅在仍处于换备阶段且换备数据未就绪时有效；重试即重新走
  /// [_enterSideDecking]（成功/失败会刷新 sidingInitFailed）。
  void retrySidingInit() {
    if (state.stage is! RoomSideDecking) return;
    if (state.sidingDeck != null) return;
    state = state.copyWith(sidingInitFailed: false);
    unawaited(_enterSideDecking());
  }

  /// 将换备基准的卡码列表解析为卡信息（复用 dataService 的卡片缓存）。
  ///
  /// 无法解析的卡码用占位卡信息兜底，保证换备 UI 仍可编辑与回移。
  Future<ResolvedDeck> _resolveDeckCodes(
    List<int> main,
    List<int> extra,
    List<int> side,
  ) async {
    return (
      main: await _resolveCodeList(main),
      extra: await _resolveCodeList(extra),
      side: await _resolveCodeList(side),
    );
  }

  Future<List<CardInfo>> _resolveCodeList(List<int> codes) async {
    final result = <CardInfo>[];
    for (final code in codes) {
      CardInfo? card;
      try {
        card = await _dataService.getCard(code);
      } catch (e) {
        console.log('Failed to resolve card $code for siding: $e');
      }
      if (_disposed) return result;
      result.add(card ?? CardInfo(code: code, type: 0, name: '卡片 $code'));
    }
    return result;
  }

  /// 换备：主卡组 ↔ 副卡组的**原子互换**（一次 setState 完成两步）。
  ///
  /// 为什么需要它：换备界面的操作是「点一张主卡 + 点一张副卡 = 互换」，
  /// 而 [moveSidingCard] 一次只挪一张。连着调两次会踩到同一个坑——第一次
  /// 调用已经重建了 state，第二次调用里的 `index` 仍按**旧列表**解释，
  /// 于是把错误的卡挪走（副卡组先少一张，主卡组的下标就整体前移）。
  ///
  /// [battleIndex] 是主卡组/额外卡组分区内的下标，[sideIndex] 是副卡组内的。
  /// 任一张是额外卡组类型就自动走额外卡组分区（YGOPro 不允许主↔额外互换）。
  ///
  /// 返回是否执行了互换。
  bool swapSidingCards({
    required int battleIndex,
    required int sideIndex,
    SidingZone battleZone = SidingZone.main,
  }) {
    if (state.stage is! RoomSideDecking) return false;
    final siding = state.sidingDeck;
    if (siding == null) return false;

    final battle = switch (battleZone) {
      SidingZone.main => siding.main,
      SidingZone.extra => siding.extra,
      SidingZone.side => siding.side,
    };
    if (battleZone == SidingZone.side) return false;
    if (battleIndex < 0 || battleIndex >= battle.length) return false;
    if (sideIndex < 0 || sideIndex >= siding.side.length) return false;

    final fromBattle = battle[battleIndex];
    final fromSide = siding.side[sideIndex];
    // 分区与卡类型必须匹配：额外卡组类型只能进额外卡组，反之亦然。
    final fromBattleIsExtra = _isExtraDeckType(fromBattle);
    final fromSideIsExtra = _isExtraDeckType(fromSide);
    if (fromSideIsExtra != (battleZone == SidingZone.extra)) return false;
    if (fromBattleIsExtra != fromSideIsExtra) return false;

    final main = [...siding.main];
    final extra = [...siding.extra];
    final side = [...siding.side];

    // 从出战区摘掉、把副卡放进去（放同一位置，保持卡组顺序稳定）。
    switch (battleZone) {
      case SidingZone.main:
        main[battleIndex] = fromSide;
      case SidingZone.extra:
        extra[battleIndex] = fromSide;
      case SidingZone.side:
        return false;
    }
    side[sideIndex] = fromBattle;

    state = state.copyWith(
      sidingDeck: (main: main, extra: extra, side: side),
      sidingSubmitted: false,
    );
    return true;
  }

  /// 换备：把 [from] 分区下标 [index] 处的卡移动到 [to] 分区。
  ///
  /// 只允许 主卡组↔副卡组、额外卡组↔副卡组；主卡组↔额外卡组非法
  /// （YGOPro 换备规则）。返回是否执行了移动：
  /// 分区对非法、下标越界、不在换备阶段或换备数据未就绪时为 false。
  bool moveSidingCard(SidingZone from, SidingZone to, int index) {
    if (state.stage is! RoomSideDecking) return false;
    final siding = state.sidingDeck;
    if (siding == null || from == to) return false;
    final isMainExtraSwap =
        (from == SidingZone.main && to == SidingZone.extra) ||
        (from == SidingZone.extra && to == SidingZone.main);
    if (isMainExtraSwap) return false;
    final fromList = switch (from) {
      SidingZone.main => siding.main,
      SidingZone.extra => siding.extra,
      SidingZone.side => siding.side,
    };
    if (index < 0 || index >= fromList.length) return false;
    final card = fromList[index];
    // YGOPro 规则兜底：额外卡组类型只能 额外↔副，其余卡只能 主↔副。
    // 面板按类型隐藏按钮，这里拦截绕过面板的非法移动。
    final isExtraType = _isExtraDeckType(card);
    if (to == SidingZone.main && isExtraType) return false;
    if (to == SidingZone.extra && !isExtraType) return false;
    final main = [...siding.main];
    final extra = [...siding.extra];
    final side = [...siding.side];
    switch (from) {
      case SidingZone.main:
        main.removeAt(index);
      case SidingZone.extra:
        extra.removeAt(index);
      case SidingZone.side:
        side.removeAt(index);
    }
    switch (to) {
      case SidingZone.main:
        main.add(card);
      case SidingZone.extra:
        extra.add(card);
      case SidingZone.side:
        side.add(card);
    }
    state = state.copyWith(
      sidingDeck: (main: main, extra: extra, side: side),
      // 提交后再拖卡 = 重新进入编辑态，界面从「等待对手」退回编辑版式。
      sidingSubmitted: false,
    );
    return true;
  }

  /// 换备：放弃当前编辑，恢复为基准构成。
  ///
  /// 同时清掉提交标记：重置后草稿与基准一致，界面应退回编辑版式
  /// （服务端那边仍收着上一份提交，所以「重新提交」按钮依然可用）。
  void resetSiding() {
    if (state.stage is! RoomSideDecking) return;
    final baseline = state.sidingBaseline;
    if (baseline == null) return;
    state = state.copyWith(
      sidingDeck: (
        main: [...baseline.main],
        extra: [...baseline.extra],
        side: [...baseline.side],
      ),
      sidingSubmitted: false,
    );
  }

  /// 换备确认：提交换备后的卡组并 ready。
  ///
  /// 前置条件：处于换备阶段、换备数据已就绪、各分区数量与基准一致；
  /// 数量一致时再执行与 [selectDeck] 相同的禁限卡表校验。
  /// 返回 null 表示已提交；返回非空字符串为失败原因（页面负责展示）。
  ///
  /// 提交成功后新构成替换 [DuelRoomState.submittedDeck]，
  /// 成为下一局换备的数量基准。
  Future<String?> confirmSiding() async {
    if (state.stage is! RoomSideDecking) return '当前不在换备阶段';
    final siding = state.sidingDeck;
    final baseline = state.sidingBaseline;
    if (siding == null || baseline == null) return '换备数据尚未就绪';
    if (siding.main.length != baseline.main.length ||
        siding.extra.length != baseline.extra.length ||
        siding.side.length != baseline.side.length) {
      return '卡组数量与基准不一致，无法提交';
    }
    final legality = await _validateDeckLegality(
      siding.main,
      siding.extra,
      siding.side,
    );
    if (_disposed) return null;
    // 校验往返期间服务器可能已推进阶段（如对手超时判负直接结束），
    // 此时不应再向旧阶段提交卡组。
    if (state.stage is! RoomSideDecking) return '换备阶段已结束';
    if (legality != null && legality.errors.isNotEmpty) {
      return '卡组不合规: ${legality.errors.first}';
    }
    final mainCodes = siding.main.map((c) => c.code).toList();
    final extraCodes = siding.extra.map((c) => c.code).toList();
    final sideCodes = siding.side.map((c) => c.code).toList();
    // 一次性命令式调用（非订阅）：经 container.read 避免登记依赖。
    // 若用 ref.read，room→field 依赖会与 field build() watch room 构成环，
    // Riverpod 3.0 的循环依赖检测会抛 CircularDependencyError。
    ref.container
        .read(duelBoardProvider.notifier)
        .setKnownSelfExtraDeckCodes(extraCodes);
    _duelService.submitDeck(
      deckToBytes(mainCodes),
      deckToBytes(extraCodes),
      deckToBytes(sideCodes),
    );
    _duelService.ready();
    // 新构成成为下一次换备的基准。
    state = state.copyWith(
      submittedDeck: (main: mainCodes, extra: extraCodes, side: sideCodes),
      sidingBaseline: (
        main: [...siding.main],
        extra: [...siding.extra],
        side: [...siding.side],
      ),
      // 冻结提交时的构成：等待对手界面展示「换备后卡组」，此后玩家继续
      // 拖动草稿也不会影响这份快照。
      sidingSnapshot: (
        main: [...siding.main],
        extra: [...siding.extra],
        side: [...siding.side],
      ),
      sidingSubmitted: true,
    );
    return null;
  }

  /// 获取禁限卡表（同步；卡表服务已本地缓存）。
  LfTable? getLfTable(int hash) => _dataService.getLfTable(hash);

  Future<List<CardInfo>> _resolveCards(List<DeckCard> deckCards) async {
    final result = <CardInfo>[];
    for (final dc in deckCards) {
      CardInfo? card;
      try {
        card = await _dataService.getCard(dc.code);
      } catch (e) {
        console.log('Failed to resolve card ${dc.code}: $e');
      }
      if (_disposed) return result;
      // 提交协议只需要卡号，不能因本地资料未加载而删掉卡片。
      final resolved =
          card ?? CardInfo(code: dc.code, type: 0, name: '卡片 ${dc.code}');
      for (var i = 0; i < dc.count; i++) {
        result.add(resolved);
      }
    }
    return result;
  }
}
