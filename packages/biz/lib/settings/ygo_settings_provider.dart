import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'ygo_settings_state.dart';

export 'ygo_settings_state.dart';

part 'ygo_settings_provider.g.dart';

/// 设置状态的 Notifier 基类：默认纯内存、无持久化。
/// 宿主 app 通过 [ygoSettingsProvider.overrideWith] 注入带
/// SharedPreferences 持久化的实现（见 modules/ygo_settings）。
///
/// keepAlive: true 保持手写 NotifierProvider 语义（全局设置常驻）。
@Riverpod(keepAlive: true)
class YgoSettingsNotifier extends _$YgoSettingsNotifier {
  @override
  YgoSettings build() => YgoSettings.defaults;

  void setShowChain1Animation(bool value) =>
      state = state.copyWith(showChain1Animation: value);

  void setAutoMonsterPosition(bool value) =>
      state = state.copyWith(autoMonsterPosition: value);

  void setAutoSpellTrapPosition(bool value) =>
      state = state.copyWith(autoSpellTrapPosition: value);

  void setSpectateJumpToCurrent(bool value) =>
      state = state.copyWith(spectateJumpToCurrent: value);

  void setReplaySpeedFactor(double value) =>
      state = state.copyWith(replaySpeedFactor: value);
}

/// 打开全局设置弹窗的函数指针 provider。默认 null，由宿主 app override 注入。
@Riverpod(keepAlive: true)
ShowYgoSettingsDialog? showYgoSettingsDialog(Ref ref) => null;
