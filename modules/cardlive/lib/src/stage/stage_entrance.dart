import 'package:flutter_scene/scene.dart' as scene;
import 'package:vector_math/vector_math.dart' as vm;

enum EntranceSound { breach, blast, thunder }

typedef StageShot = ({
  vm.Vector3 target,
  double yaw,
  double pitch,
  double radius,
});

/// 每个演员独享的召唤演出。模型相对站位变换，粒子和镜头使用世界坐标。
abstract class StageEntrance {
  final scene.Node effects = scene.Node();
  double get duration;
  ({String name, double time})? motion(double t) => null;
  double? get roarTime => null;
  List<(double, EntranceSound)> get sounds => const [];
  void finish() {}

  double get arrivalTime;
  vm.Matrix4 transform(double t, vm.Vector3 slot);
  void tickEffects(double t, vm.Vector3 slot);
  StageShot shot(double t, vm.Vector3 slot);
}

double entranceEase(double time, double from, double to) {
  final u = ((time - from) / (to - from)).clamp(0.0, 1.0);
  return u * u * (3 - 2 * u);
}
