import 'package:account_mycard/mycard_account_provider.dart';
import 'package:biz/service_singleton.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:resource_data/deck_info.dart';
import 'package:resource_data/ygo_data.dart' show IDeckService;
import 'package:resource_deck_mdpro3/services/deck_api_client.dart';

part 'my_decks_controller.g.dart';

/// 我的卡组数据：本地（自建 + 内置）与当前账号的云卡组。
class MyDecksData {
  const MyDecksData({
    this.decks = const [],
    this.cloudDecks = const [],
    this.cloudError,
    this.loggedIn = false,
  });

  /// 本地卡组（含内置卡组）。
  final List<DeckInfo> decks;

  /// 云卡组（MDPro3 服务端同步列表）。
  final List<MdPro3DeckInfo> cloudDecks;

  /// 云卡组拉取失败原因（未登录或成功时为 null）。
  final String? cloudError;

  /// 当前是否已登录 MyCard 账号。
  final bool loggedIn;

  int get totalCount => decks.length + cloudDecks.length;
}

/// 我的卡组（本地 ygo_deck_mycard + 云端 MDPro3）控制器。
@Riverpod(keepAlive: true)
class MyDecksController extends _$MyDecksController {
  @override
  AsyncValue<MyDecksData> build() {
    // 登录态变化（登录/退出/恢复）时重新拉取本地与云卡组。
    ref.watch(myCardAccountProvider);
    Future.microtask(refresh);
    return const AsyncValue.loading();
  }

  IDeckService get _decks => ServiceSingleton.instance.dataService;

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    final result = await AsyncValue.guard(_load);
    // 登录态变化可能触发重建（旧 notifier 已销毁），此时丢弃过期结果。
    if (!ref.mounted) return;
    state = result;
  }

  Future<MyDecksData> _load() async {
    final local = await _decks.loadDeckList();
    final cloud = await _loadCloud();
    return MyDecksData(
      decks: local,
      cloudDecks: cloud.decks,
      cloudError: cloud.error,
      loggedIn: cloud.loggedIn,
    );
  }

  Future<({List<MdPro3DeckInfo> decks, String? error, bool loggedIn})>
  _loadCloud() async {
    MyCardAccount? account;
    try {
      await ref.read(myCardAccountProvider.notifier).ensureLoaded();
      account = ref.read(myCardAccountProvider);
    } catch (_) {
      account = null;
    }
    if (account == null || account.token.isEmpty) {
      return (
        decks: const <MdPro3DeckInfo>[],
        error: null,
        loggedIn: false,
      );
    }
    try {
      final api = DeckApiClient();
      try {
        final remote = await api.fetchUserDecks(
          userId: account.id,
          token: account.token,
        );
        return (decks: remote, error: null, loggedIn: true);
      } finally {
        api.dispose();
      }
    } catch (e) {
      return (
        decks: const <MdPro3DeckInfo>[],
        error: '$e',
        loggedIn: true,
      );
    }
  }

  Future<MyCardAccount?> _account() async {
    try {
      await ref.read(myCardAccountProvider.notifier).ensureLoaded();
      final account = ref.read(myCardAccountProvider);
      if (account == null || account.token.isEmpty) return null;
      return account;
    } catch (_) {
      return null;
    }
  }

  Future<bool> deleteDeck(String name) async {
    final ok = await _decks.deleteDeck(name);
    if (ok) await refresh();
    return ok;
  }

  Future<bool> saveDeck(DeckInfo deck) async {
    final ok = await _decks.saveDeck(deck);
    if (ok) await refresh();
    return ok;
  }

  /// 把市场卡组落到本地成为自建卡组（市场详情「使用该卡组」）。
  Future<bool> copyToLocal(DeckInfo deck, {String? rename}) async {
    final copy = deck.toDeckInfoCopy(rename: rename);
    return saveDeck(copy);
  }

  /// 导入 YDK 文本为新卡组。
  Future<DeckInfo?> importYdk(String content, String name) async {
    final deck = await _decks.importFromYdk(content, name);
    if (deck != null) await refresh();
    return deck;
  }

  /// 把本地卡组上传为新的云卡组，成功后刷新列表。
  Future<({String? deckId, String? error})> uploadToCloud(
    DeckInfo deck,
  ) async {
    final account = await _account();
    if (account == null) {
      return (deckId: null, error: '请先在首页登录 MyCard 账号');
    }
    String? createdId;
    try {
      final api = DeckApiClient();
      try {
        createdId = await api.generateDeckId();
        await api.uploadDeck(
          deck: MdPro3DeckInfo(
            deckId: createdId,
            name: deck.deckName,
            contributor: account.username,
            userId: account.id,
            mainDeck: deck.mainDeck,
            extraDeck: deck.extraDeck,
            sideDeck: deck.sideDeck,
            coverCode: _coverCodeOf(deck),
          ),
          userId: account.id,
          contributor: account.username,
          token: account.token,
        );
      } finally {
        api.dispose();
      }
      await refresh();
      return (deckId: createdId, error: null);
    } catch (e) {
      return (deckId: null, error: '$e');
    }
  }

  /// 删除云卡组（MDPro3 同步接口）。
  Future<({bool ok, String? error})> deleteCloudDeck(
    MdPro3DeckInfo deck,
  ) async {
    final account = await _account();
    if (account == null) {
      return (ok: false, error: '请先在首页登录 MyCard 账号');
    }
    try {
      final api = DeckApiClient();
      try {
        await api.deleteDeck(
          deckId: deck.deckId,
          userId: account.id,
          contributor: account.username,
          token: account.token,
        );
      } finally {
        api.dispose();
      }
      await refresh();
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: '$e');
    }
  }

  /// 切换云卡组公开/私密（成功后同步本地列表状态）。
  Future<({bool ok, String? error})> setCloudDeckPublic(
    MdPro3DeckInfo deck,
    bool isPublic,
  ) async {
    final account = await _account();
    if (account == null) {
      return (ok: false, error: '请先在首页登录 MyCard 账号');
    }
    try {
      final api = DeckApiClient();
      try {
        await api.toggleDeckPublic(
          deckId: deck.deckId,
          userId: account.id,
          isPublic: isPublic,
          token: account.token,
        );
      } finally {
        api.dispose();
      }
      if (!ref.mounted) return (ok: true, error: null);
      final current = state.asData?.value;
      if (current != null) {
        state = AsyncValue.data(
          MyDecksData(
            decks: current.decks,
            cloudDecks: [
              for (final d in current.cloudDecks)
                if (d.deckId == deck.deckId)
                  d.copyWith(isPublic: isPublic)
                else
                  d,
            ],
            cloudError: current.cloudError,
            loggedIn: current.loggedIn,
          ),
        );
      }
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: '$e');
    }
  }

  /// 把云卡组复制到本地成为自建卡组。
  Future<bool> copyCloudToLocal(MdPro3DeckInfo deck, {String? rename}) {
    return saveDeck(deck.toDeckInfo(deckName: rename ?? deck.name));
  }

  static int? _coverCodeOf(DeckInfo deck) {
    if (deck.mainDeck.isNotEmpty) return deck.mainDeck.first.code;
    if (deck.extraDeck.isNotEmpty) return deck.extraDeck.first.code;
    return null;
  }
}

/// DeckInfo 复制助手（改名的拷贝）。
extension DeckInfoCopy on DeckInfo {
  DeckInfo toDeckInfoCopy({String? rename}) => DeckInfo(
    deckName: rename ?? deckName,
    mainDeck: mainDeck
        .map((c) => DeckCard(code: c.code, count: c.count))
        .toList(),
    extraDeck: extraDeck
        .map((c) => DeckCard(code: c.code, count: c.count))
        .toList(),
    sideDeck: sideDeck
        .map((c) => DeckCard(code: c.code, count: c.count))
        .toList(),
  );
}
