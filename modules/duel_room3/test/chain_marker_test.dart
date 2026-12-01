/// 连锁徽标（设计稿 `03 动效时间轴` 第 06 行）的状态机断言。
///
/// 06 行只给了「240ms 弹出」与「CHAIN_END 复位」两个语义，没有设计帧；
/// 这里桩死弹出时长、收尾时长与显隐状态，防止后续调尺寸时把时长带偏。
library;

import 'package:duel_room3/field/fx/chain_marker_component.dart';
import 'package:flame_3d/camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

ChainMarkerComponent makeMarker() => ChainMarkerComponent(
  camera: CameraComponent3D(),
  anchor: Vector3(0, 1.2, 0),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('时长常量对齐 06 行：弹出 240ms、收尾 160ms', () {
    expect(ChainMarkerComponent.popDuration, closeTo(0.24, 1e-9));
    expect(ChainMarkerComponent.dismissDuration, closeTo(0.16, 1e-9));
    // 收尾不得长于弹出，否则会拖住下一次连锁
    expect(
      ChainMarkerComponent.dismissDuration,
      lessThanOrEqualTo(ChainMarkerComponent.popDuration),
    );
  });

  test('show → 240ms 内缩放到 1.0，序号可取', () async {
    final marker = makeMarker();
    await marker.onLoad();
    expect(marker.isShowing, isFalse);

    marker.show(2);
    expect(marker.isShowing, isTrue);
    expect(marker.chainIndex, 2);

    // 半程：easeOutBack 已过冲/接近满格，但还没到 1
    marker.update(0.12);
    final mid = marker.scale.x;
    expect(mid, greaterThan(0.5));
    expect(mid, lessThan(1.2)); // easeOutBack 允许轻微过冲

    marker.update(0.12);
    expect(marker.scale.x, closeTo(1.0, 1e-6));
    expect(marker.isShowing, isTrue);
  });

  test('hide → 160ms 收回并卸载（CHAIN_END 复位）', () async {
    final marker = makeMarker();
    await marker.onLoad();
    marker.show(1);
    marker.update(0.24);
    expect(marker.scale.x, closeTo(1.0, 1e-6));

    marker.hide();
    // 收尾开始：还没到 0，也还没卸载
    marker.update(0.08);
    expect(marker.scale.x, lessThan(0.9));
    expect(marker.scale.x, greaterThan(0.0));

    marker.update(0.09); // 累计 170ms > 160ms
    expect(marker.isShowing, isFalse);
    expect(marker.isMounted, isFalse);
  });

  test('未弹出就 hide：直接摘牌，不留在场上缩成 0', () async {
    final marker = makeMarker();
    await marker.onLoad();
    marker.hide();
    expect(marker.isShowing, isFalse);
    expect(marker.isMounted, isFalse);
  });

  test('连续 show 复用同一徽标，只换序号不叠加', () async {
    final marker = makeMarker();
    await marker.onLoad();
    marker.show(1);
    marker.update(0.24);
    final childrenAfterFirst = marker.children.length;

    marker.show(3);
    expect(marker.chainIndex, 3);
    expect(marker.children, hasLength(childrenAfterFirst));
    // 重新弹出：先缩回 0.01 再长回来
    marker.update(0.01);
    expect(marker.scale.x, lessThan(1.0));
  });
}
