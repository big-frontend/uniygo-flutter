/// 破坏爆发粒子断言（不依赖 GPU）。
///
/// 效果破坏 / 战斗破坏都必须有明显的爆发粒子，且两者的主色与数量不同，
/// 并叠加白色亮粒子。
library;

import 'dart:ui' as ui;

import 'package:duel_room3/field/vfx/board_vfx_component.dart';
import 'package:duel_room3/field/vfx/vfx_runtime.dart';
import 'package:duel_room3/theme/cyber_skin.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:flutter_test/flutter_test.dart';

const _white = ui.Color(0xFFFFFFFF);

Future<void> _resetRuntime() async {
  final runtime = VfxRuntime.instance;
  runtime.configure(CameraComponent3D());
  await runtime.onLoad();
}

List<MeshComponent> _particleComponents() =>
    VfxRuntime.instance.particles.children.whereType<MeshComponent>().toList();

List<UnlitMaterial> _particleMaterials() => [
  for (final component in _particleComponents())
    (component.mesh as PlaneMesh).surfaces.first.material as UnlitMaterial,
];

int _countColor(List<UnlitMaterial> materials, ui.Color color) =>
    materials.where((m) => m.albedoColor == color).length;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    CyberSkin.enabled.value = true;
  });

  test('效果破坏：紫色主粒子 + 白色亮粒子，从卡面上方爆发', () async {
    await _resetRuntime();
    final at = Vector3(1.2, 0.03, -0.4);
    BoardVfxComponent().playDestroyVfx(at);

    final materials = _particleMaterials();
    expect(_countColor(materials, CyberPalette.violet), 32);
    expect(_countColor(materials, _white), 8);
    expect(materials, hasLength(40));

    final first = _particleComponents().first;
    expect(first.position.x, closeTo(at.x, 1e-6));
    expect(first.position.z, closeTo(at.z, 1e-6));
    expect(first.position.y, closeTo(at.y + 0.16, 1e-6));
  });

  test('战斗破坏：主色不同于效果破坏且粒子更多', () async {
    await _resetRuntime();
    final at = Vector3(0, 0, 0);
    BoardVfxComponent().playDestroyVfx(at, battle: true);

    final battleMaterials = _particleMaterials();
    expect(_countColor(battleMaterials, CyberPalette.impact), 42);
    expect(_countColor(battleMaterials, _white), 12);

    await _resetRuntime();
    BoardVfxComponent().playDestroyVfx(at);
    final effectMaterials = _particleMaterials();

    expect(battleMaterials.length, greaterThan(effectMaterials.length));
    expect(
      battleMaterials
          .where((m) => m.albedoColor != _white)
          .map((m) => m.albedoColor)
          .toSet(),
      isNot(
        equals(
          effectMaterials
              .where((m) => m.albedoColor != _white)
              .map((m) => m.albedoColor)
              .toSet(),
        ),
      ),
    );
  });

  test('经典皮肤：战斗破坏与效果破坏仍使用不同主色', () async {
    CyberSkin.enabled.value = false;
    await _resetRuntime();
    BoardVfxComponent().playDestroyVfx(Vector3(0, 0, 0), battle: true);
    final battleColors = _particleMaterials()
        .map((m) => m.albedoColor)
        .where((c) => c != _white)
        .toSet();

    await _resetRuntime();
    BoardVfxComponent().playDestroyVfx(Vector3(0, 0, 0));
    final effectColors = _particleMaterials()
        .map((m) => m.albedoColor)
        .where((c) => c != _white)
        .toSet();

    expect(battleColors, hasLength(1));
    expect(effectColors, hasLength(1));
    expect(battleColors, isNot(equals(effectColors)));
  });

  test('爆发粒子带生命期：走完后从粒子系统摘除', () async {
    await _resetRuntime();
    BoardVfxComponent().playDestroyVfx(Vector3(0, 0, 0));
    expect(_particleComponents(), isNotEmpty);

    final runtime = VfxRuntime.instance;
    for (var i = 0; i < 120; i++) {
      runtime.update(0.016);
      runtime.particles.update(0.016);
    }
    expect(_particleComponents(), isEmpty);
  });
}
