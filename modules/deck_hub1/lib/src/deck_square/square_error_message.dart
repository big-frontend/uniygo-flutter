import 'package:resource_data/ygo_card_deck_exception.dart';

/// 页面显示可理解的故障原因；底层异常仅留在调试日志。
String squareErrorMessage(Object error) {
  if (error is YgoCardDeckException) {
    return switch (error.type) {
      YgoCardDeckErrorType.networkError => '暂时无法连接卡组市场，请检查网络后重试。',
      YgoCardDeckErrorType.timeout => '卡组市场响应超时，请稍后重试。',
      YgoCardDeckErrorType.serverError => '卡组市场服务暂时不可用，请稍后重试。',
      YgoCardDeckErrorType.unauthorized => '卡组市场暂时拒绝访问，请稍后重试。',
      YgoCardDeckErrorType.parseError => '卡组市场返回的数据异常，请稍后重试。',
      _ => '卡组加载失败，请稍后重试。',
    };
  }
  return '卡组加载失败，请稍后重试。';
}
