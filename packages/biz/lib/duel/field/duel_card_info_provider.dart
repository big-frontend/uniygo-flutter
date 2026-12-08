import 'dart:async';

import 'package:applog/console.dart' as console;
import 'package:biz/service_providers.dart';
import 'package:biz/ygo_data_service.dart';
import 'package:resource_data/card_info.dart' as pkg;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import '../states/duel_card_info_state.dart';

part 'duel_card_info_provider.g.dart';

/// 卡信息加载与缓存版本通知。
///
/// 加载成功后还会回填场上怪兽缺失的基础攻守——那一步写的是 board 字段，
/// 因此显式调用 duelBoardProvider.notifier.backfillBattleStats(info)，
/// 不把场地数据复制到本类。
@Riverpod(keepAlive: true)
class DuelCardInfoNotifier extends _$DuelCardInfoNotifier {
  late YgoDataService _dataService;
  bool _disposed = false;

  /// 批量预加载期间挂起的加载数；归零时统一触发一次版本通知。
  int _pendingCardLoads = 0;

  /// 批量预加载期间是否有新卡信息入库（决定归零时要不要通知）。
  bool _cardCacheDirty = false;

  @override
  DuelCardInfoState build() {
    _dataService = ref.watch(dataServiceProvider);
    ref.onDispose(() => _disposed = true);
    return const DuelCardInfoState();
  }

  /// 获取卡片信息（同步读取 dataService 缓存，未命中返回 null）。
  pkg.CardInfo? getCardInfo(int code) => _dataService.getCardCached(code);

  String getCardImageUrl(int code) => _dataService.getCardImageUrl(code);

  /// 异步预加载卡片信息（缓存判断在 dataService.getCard 内部）。
  ///
  /// 批量预加载（preloadCardInfos 并发多张）时不再每张各触发一次
  /// 版本通知：等本批全部加载完成后只通知一次，避免高频重建。
  Future<void> ensureCardInfo(int code) async {
    _pendingCardLoads++;
    try {
      final info = await _dataService.getCard(code);
      if (info != null) {
        _cardCacheDirty = true;
        ref.read(duelBoardProvider.notifier).backfillBattleStats(info);
      }
    } catch (e) {
      console.log('Failed to load card info for $code: $e');
    }
    _pendingCardLoads--;
    if (_pendingCardLoads <= 0) {
      _pendingCardLoads = 0;
      if (_cardCacheDirty && !_disposed) {
        _cardCacheDirty = false;
        // 缓存填充后递增版本号通知订阅方；无参 copyWith 对 select
        // 订阅者不产生信号，必须显式改字段。
        state = state.copyWith(version: state.version + 1);
      }
    }
  }

  /// 批量预加载：只对正卡号发起。
  void preloadCardInfos(Iterable<int> codes) {
    for (final code in codes) {
      if (code > 0) unawaited(ensureCardInfo(code));
    }
  }
}
