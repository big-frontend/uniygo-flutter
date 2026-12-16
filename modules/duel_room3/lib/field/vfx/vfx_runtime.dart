import 'dart:async';

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';

import '../util/tween_3d.dart';
import 'digit_atlas.dart';
import 'particle_system_3d.dart';

/// VFX 运行时：所有场地动效共享的补间、粒子与临时组件生命周期。
///
/// 只提供跨 provider 的基础设施，不承载某个业务状态的演出语义；
/// 具体动效按 provider 拆到 `*_vfx_component.dart`。
class VfxRuntime extends Component3D {
  VfxRuntime({required this.camera})
    : particles = ParticleSystem3D(camera: camera);

  final CameraComponent3D camera;
  final ParticleSystem3D particles;
  final TweenEngine3D tweens = TweenEngine3D();
  final List<Component3D> _transient = [];

  @override
  Future<void> onLoad() async {
    await DigitAtlas.instance.ensureBaked();
    await add(particles);
  }

  /// 延迟 [delay] 秒后执行 [fn]（借道补间引擎的空标量补间）。
  void after(double delay, void Function() fn) {
    if (delay <= 0) {
      fn();
      return;
    }
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: delay,
        apply: (_) {},
        onComplete: fn,
      ),
    );
  }

  /// 挂入一个临时效果组件，[ttl] 到期后自动摘除并回调。
  void spawnTransient(
    Component3D component, {
    required double ttl,
    void Function()? onDone,
  }) {
    _transient.add(component);
    add(component);
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: ttl,
        apply: (_) {},
        onComplete: () {
          component.removeFromParent();
          _transient.remove(component);
          onDone?.call();
        },
      ),
    );
  }

  @override
  void update(double dt) {
    tweens.tick(dt);
  }
}
