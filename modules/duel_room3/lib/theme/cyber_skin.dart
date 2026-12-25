export 'cyber_palette.dart';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 房间场景特效开关。保留原有偏好键，控制环境粒子和战斗演出强度。
abstract final class CyberSkin {
  static const String _prefsKey = 'duel_room3_cyber_skin';

  /// 当前生效状态（全局可听）。
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  static bool get isOn => enabled.value;

  /// 启动时恢复偏好（决斗场地页 initState 调用）。
  static Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_prefsKey) ?? true;
  }

  static Future<void> set(bool value) async {
    enabled.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }

  static Future<void> toggle() => set(!enabled.value);
}
