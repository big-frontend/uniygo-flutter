import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../summon_game_3d.dart';

/// 电子龙召唤 3D 演出 overlay：透明覆盖在 Flame 场地上方（不拦截指针），
/// 把目标卡槽的屏幕坐标换算到 3D 场景的 z=0 平面，演出结束自动移除。
class SummonOverlay3D extends StatefulWidget {
  const SummonOverlay3D({
    super.key,
    required this.targetCenter,
    required this.onDone,
    this.cardPassword,
  });

  /// 目标卡槽中心（overlay 局部逻辑像素坐标）。
  final Offset targetCenter;

  /// 演出结束回调。
  final VoidCallback onDone;

  /// 卡片密码（可选），传参如青眼白龙卡密 89631139。
  final int? cardPassword;

  @override
  State<SummonOverlay3D> createState() => _SummonOverlay3DState();
}

class _SummonOverlay3DState extends State<SummonOverlay3D> {
  SummonGame3D? _game;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final game = _game ??= _createGame(size);
          return GameWidget(game: game);
        },
      ),
    );
  }

  SummonGame3D _createGame(Size size) {
    return SummonGame3D(
      dragonTarget: SummonGame3D.screenToWorld(widget.targetCenter, size),
      onDone: widget.onDone,
      cardPassword: widget.cardPassword,
    );
  }
}
