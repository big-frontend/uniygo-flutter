import 'package:vector_math/vector_math.dart';

/// 一段运镜：目标机位 + 注视点 + 时长。
///
/// 由桥接层按演出分镜排队，`components/camera_rig.dart` 消费。
class CameraShot {
  const CameraShot({
    required this.position,
    required this.target,
    this.duration = 0.6,
  });

  final Vector3 position;
  final Vector3 target;
  final double duration;
}

/// 预设机位（HUD 按钮循环切换；桌面键盘也可扩展）。
enum CameraPreset {
  overview('俯视'),
  selfHand('我方手牌'),
  oppField('对方场地');

  const CameraPreset(this.label);

  /// 按钮 tooltip / 提示用的中文名。
  final String label;

  /// 循环切到下一个。
  CameraPreset get next =>
      CameraPreset.values[(index + 1) % CameraPreset.values.length];
}
