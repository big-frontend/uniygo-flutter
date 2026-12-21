import 'package:flutter/foundation.dart' show kIsWeb;

/// 自定义房间与远端 AI 使用的社区服务器。
enum DuelServerPreference {
  koishi('Koishi'),
  mercury233('mercury233');

  const DuelServerPreference(this.label);
  final String label;

  DuelServerPreference effectiveFor({bool isWeb = kIsWeb}) =>
      isWeb ? koishi : this;
}
