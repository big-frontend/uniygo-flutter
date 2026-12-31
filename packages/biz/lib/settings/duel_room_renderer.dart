import 'package:flutter/foundation.dart';

/// 决斗房渲染实现偏好（全局设置项，由 ygoSettingsProvider 持有并持久化）。
enum DuelRoomRenderer {
  /// duel_room1：Flame 2D 渲染，全平台可用。
  room2d,

  /// duel_room3：flame_3d 纯 3D 场景，依赖 Flutter GPU（Web 不支持）。
  room3d,

  /// R2 全屏骑行使用普通房间协议。
  riding;

  static bool get ridingAvailable =>
      !kIsWeb &&
      const {
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }.contains(defaultTargetPlatform);
}
