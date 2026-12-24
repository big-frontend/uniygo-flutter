library;

/// LP 变动 toast 双方锚点的镜像关系测试。
import 'package:flutter/widgets.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

///
/// 手牌栏已改为关于屏幕水平中线严格镜像；toast 锚点（我方手牌栏
/// 正上方 / 对方手牌栏正下方）必须保持同一镜像口径。

import 'package:duel_room1/field/components/lp/lp_component.dart';
import 'package:duel_room1/field/duel_field_game.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _gameHost(DuelFieldGame game, {Size? size}) {
  final widget = RiverpodAwareGameWidget<DuelFieldGame>(
    key: GlobalKey<RiverpodAwareGameWidgetState<DuelFieldGame>>(),
    game: game,
  );
  return ProviderScope(
    child: size == null
        ? widget
        : SizedBox(width: size.width, height: size.height, child: widget),
  );
}

void main() {
  testWidgets('双方 LP toast 锚点关于屏幕水平中线镜像', (tester) async {
    final game = DuelFieldGame(listenProviders: false);
    await tester.pumpWidget(_gameHost(game));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    final selfToast = game.selfLpComponent!;
    final oppToast = game.oppoLpComponent!;
    expect(game.camera.viewport.children.query<LpComponent>(), hasLength(2));
    expect(oppToast.position.x, closeTo(selfToast.position.x, 1e-9));

    // 我方 toast 在手牌栏正上方、对方在正下方，且镜像：
    // y_opp = 画布高 - y_self（画布即视口屏幕空间）。
    expect(
      game.size.y - oppToast.position.y,
      // 局部缩放后浮点结合律不同，允许亚像素级误差（约 1e-5 px）。
      closeTo(selfToast.position.y, 1e-3),
    );
  });
}
