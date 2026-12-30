import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel/room/duel_room_provider.dart';
import '../settings/ygo_settings_provider.dart';

/// 准备房录制选项：只有参赛者可见，与全局设置共用持久化偏好。
class DuelRecordingToggle extends ConsumerWidget {
  const DuelRecordingToggle({
    super.key,
    this.scale = 1.0,
    this.activeColor,
    this.inactiveColor,
  });

  /// 局部图标缩放（由宿主按视口档位注入，默认 1.0 保持原样）。
  final double scale;
  final Color? activeColor, inactiveColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(
      duelRoomProvider.select((room) => room.selfType.isDuelist),
    )) {
      return const SizedBox.shrink();
    }
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final enabled = ref.watch(ygoSettingsProvider.select((s) => s.recordDuels));
    return IconButton(
      key: const ValueKey('record-duel-switch'),
      tooltip: enabled ? '已开启比赛录制，点击关闭' : '录制比赛，保存到本地录像',
      isSelected: enabled,
      iconSize: 24 * s,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(Icons.videocam_off_outlined, color: inactiveColor),
      selectedIcon: Icon(
        Icons.videocam,
        color: activeColor ?? Theme.of(context).colorScheme.primary,
      ),
      onPressed: () =>
          ref.read(ygoSettingsProvider.notifier).setRecordDuels(!enabled),
    );
  }
}
