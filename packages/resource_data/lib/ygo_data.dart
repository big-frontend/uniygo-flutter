import 'dart:typed_data';

import 'package:service_loader/service_loader.dart';
import 'card_info.dart';
import 'deck_info.dart';
import 'env_config.dart';
import 'lf_table.dart';

export 'card_info.dart';
export 'lf_table.dart';
export 'ygo_card_deck_exception.dart';
export 'deck_info.dart';
export 'deck_list_page.dart';

/// 卡片资源服务
abstract class ICardService implements IService {
  dynamic get envType;

  set envType(dynamic value);

  String getCardImageUrl(int code);
  Future<Uint8List> getCardImage(int code);
  Future<CardInfo?> getCard(int code);

  Future<List<CardInfo>> searchCards(String keyword);

  Future<List<CardInfo>> searchCombined({
    String? query,
    int? cardType,
    int? attribute,
    int? race,
    int maxResults = 100,
  });
}

/// 统一卡组服务接口
abstract class IDeckService implements IService {
  Future<List<DeckInfo>> loadDeckList();

  Future<DeckInfo?> loadDeck(String deckKey) {
    throw UnimplementedError('loadDeck is not implemented in IDeckService');
  }

  Future<bool> saveDeck(DeckInfo deck) {
    throw UnimplementedError('saveDeck is not implemented in IDeckService');
  }

  Future<bool> deleteDeck(String deckKey) {
    throw UnimplementedError('deleteDeck is not implemented in IDeckService');
  }

  /// 导出为 YDK 格式字符串
  String exportToYdk(DeckInfo deck) {
    throw UnimplementedError('exportToYdk is not implemented in IDeckService');
  }

  /// 从 YDK 格式字符串导入卡组
  Future<DeckInfo?> importFromYdk(String content, String deckKey) {
    throw UnimplementedError(
      'importFromYdk is not implemented in IDeckService',
    );
  }
}

abstract class IBanlistService implements IService {
  /// 校验卡组合法性（结构、同名卡、禁限卡表），返回违规文案与不合规卡张数。
  ///
  /// [lfTableHash] 指定禁限卡表；为 0 或卡表不可用时只校验结构/同名卡。
  /// 卡牌资料缺失（type == 0 占位）时无法可靠校验，返回 null。
  ({List<String> errors, int invalidCards})? validateDeck(
    List<CardInfo> main,
    List<CardInfo> extra,
    List<CardInfo> side,
    int lfTableHash,
  ) {
    throw UnimplementedError(
      'validateDeck is not implemented in IBanlistService',
    );
  }

  /// 获取已加载的指定环境禁限卡表（默认正式环境）。
  ///
  /// 卡表在启动 splash 阶段完成预加载，调用方无需再触发拉取。
  Map<int, LfTable> getAllLfTable({EnvType type = EnvType.production}) {
    throw UnimplementedError(
      'getAllLfTable is not implemented in IBanlistService',
    );
  }

  LfTable? getLfTable(int hash) {
    throw UnimplementedError(
      'getLfTable is not implemented in IBanlistService',
    );
  }

  /// 拉取指定环境的禁限卡表（lflist.conf），返回 hash → LfTable。
  ///
  /// 已加载过的环境应直接返回缓存，不重复发起网络请求。
  Future<Map<int, LfTable>> fetchBanlists(EnvConfig config) async {
    throw UnimplementedError(
      'fetchBanlists is not implemented in IBanlistService',
    );
  }
}
