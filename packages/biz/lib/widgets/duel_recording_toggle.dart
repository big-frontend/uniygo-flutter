import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../duel/room/duel_room_provider.dart';
import '../settings/ygo_settings_provider.dart';

/// 准备房录制选项：只有参赛者可见，与全局设置共用持久化偏好。
class DuelRecordingToggle extends ConsumerWidget {
  const DuelRecordingToggle({super.key, this.scale = 1.0});

  /// 局部文字/密度缩放（由宿主按视口档位注入，默认 1.0 保持原样）。
  final double scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(
      duelRoomProvider.select((room) => room.selfType.isDuelist),
    )) {
      return const SizedBox.shrink();
    }
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    return SwitchListTile.adaptive(
      key: const ValueKey('record-duel-switch'),
      contentPadding: EdgeInsets.zero,
      dense: s <= 1.0,
      visualDensity: s <= 1.0 ? VisualDensity.compact : null,
      title: Text('录制本场比赛', style: TextStyle(fontSize: 15 * s)),
      subtitle: Text('保存到本地录像', style: TextStyle(fontSize: 12.5 * s)),
      value: ref.watch(ygoSettingsProvider.select((s) => s.recordDuels)),
      onChanged: ref.read(ygoSettingsProvider.notifier).setRecordDuels,
    );
  }
}
