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
