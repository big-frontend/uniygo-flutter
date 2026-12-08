
import 'package:flutter/foundation.dart';



/// 卡信息缓存状态：只承载「缓存有更新」的版本号。
///
/// 卡名/卡图本体缓存在 dataService 内（跨 Flame / Widget 复用），这里
/// 只保留一个订阅信号，供检视器/确认面板等细粒度 Consumer watch。
///
/// 从 DuelBoardState 单独拆出：卡图是开局阶段连续填充的高频事件，
/// 若版本号留在场地事实里，每次入库都会把整块场地重建一遍。
@immutable
class DuelCardInfoState {
  const DuelCardInfoState({this.version = 0});

  /// 每次有新卡信息入库后自增，订阅方据此刷新卡名。
  final int version;

  DuelCardInfoState copyWith({int? version}) =>
      DuelCardInfoState(version: version ?? this.version);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DuelCardInfoState && other.version == version;
  }

  @override
  int get hashCode => version.hashCode;

  @override
  String toString() => 'DuelCardInfoState(version: $version)';
}
