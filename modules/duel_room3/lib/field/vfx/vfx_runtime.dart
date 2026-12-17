import 'dart:async';

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';

import '../util/tween_3d.dart';
import 'digit_atlas.dart';
import 'particle_system_3d.dart';

/// VFX 全局单例运行时：所有场地动效共享的相机、补间、粒子与临时组件生命周期。
///
/// 场景装配时调用 [configure] 绑定当前 [CameraComponent3D]；
/// 各动效组件/效果类直接通过 [VfxRuntime.instance] 访问，不再构造注入。
class VfxRuntime extends Component3D {
  VfxRuntime._();

  static final VfxRuntime instance = VfxRuntime._();

  CameraComponent3D? _camera;
  ParticleSystem3D? _particles;
  final TweenEngine3D tweens = TweenEngine3D();
  final List<Component3D> _transient = [];

  bool get isConfigured => _camera != null;

  CameraComponent3D get camera {
    final value = _camera;
    if (value == null) {
      throw StateError('VfxRuntime 尚未 configure(camera)');
    }
    return value;
  }

  ParticleSystem3D get particles {
    final value = _particles;
    if (value == null) {
      throw StateError('VfxRuntime 尚未 configure(camera)');
    }
    return value;
  }

  /// 绑定当前场景相机并重置共享运行时状态（重进对局/测试复用）。
  void configure(CameraComponent3D camera) {
    if (parent != null) removeFromParent();
    for (final component in _transient) {
      if (component.parent == this) component.removeFromParent();
    }
    _transient.clear();
    tweens.clear();
    final oldParticles = _particles;
    if (oldParticles != null && oldParticles.parent == this) {
      oldParticles.removeFromParent();
    }
    _camera = camera;
    _particles = ParticleSystem3D(camera: camera);
  }

  @override
  Future<void> onLoad() async {
    await DigitAtlas.instance.ensureBaked();
    final value = _particles ??= ParticleSystem3D(camera: camera);
    if (value.parent == null) await add(value);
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
