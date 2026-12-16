import 'package:biz/duel/states/duel_lp_state.dart';
import 'package:duel_room3/field/components/lp/lp_component.dart';
import 'package:duel_room3/field/vfx/vfx_runtime.dart';
import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('self/opp 两个 LpComponent 各自绑定锚点，show 可显式覆盖 anchor', () async {
    final runtime = VfxRuntime(camera: CameraComponent3D());
    final selfLp = LpComponent(runtime: runtime, anchor: Vector3(1, 2, 3));
    final oppoLp = LpComponent(runtime: runtime, anchor: Vector3(-4, -5, -6));
    await selfLp.onLoad();
    await oppoLp.onLoad();
    final selfMesh = selfLp.children.whereType<MeshComponent>().single;
    final oppoMesh = oppoLp.children.whereType<MeshComponent>().single;

    selfLp.show(
      const LpChangeEvent(player: 0, delta: -500, kind: LpChangeKind.damage),
      anchor: Vector3(9, 8, 7),
    );
    expect(selfMesh.position.x, closeTo(9, 1e-6));
    expect(selfMesh.position.z, closeTo(7, 1e-6));

    selfLp.show(
      const LpChangeEvent(player: 0, delta: 300, kind: LpChangeKind.recover),
    );
    expect(selfMesh.position.x, closeTo(1, 1e-6));
    expect(selfMesh.position.z, closeTo(3, 1e-6));

    oppoLp.show(
      const LpChangeEvent(player: 1, delta: 300, kind: LpChangeKind.recover),
    );
    expect(oppoMesh.position.x, closeTo(-4, 1e-6));
    expect(oppoMesh.position.z, closeTo(-6, 1e-6));

    oppoLp.show(
      const LpChangeEvent(player: 1, delta: -200, kind: LpChangeKind.pay),
      anchor: Vector3(0, 0, 42),
    );
    expect(oppoMesh.position.z, closeTo(42, 1e-6));
  });
}
