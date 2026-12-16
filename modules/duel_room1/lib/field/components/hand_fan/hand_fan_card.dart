import 'package:flame/components.dart';
import 'package:flame/effects.dart';

import '../card/card_component.dart';

/// 单张手牌的运动/显示状态；卡体本身是 [CardComponent]（只管画）。
class HandFanCard {
  HandFanCard({required this.index, required this.card});

  final int index;
  final CardComponent card;
  int code = 0;

  /// 扇形基准中心（组件局部坐标 = 屏幕坐标）。
  final Vector2 baseCenter = Vector2.zero();

  double shuffleDx = 0;
  double lift = 0;

  bool selected = false;
  bool highlighted = false;
  bool checked = false;
  bool dimmed = false;
  bool hovered = false;
  bool concealed = false;

  Effect? liftFx;
  Effect? scaleFx;

  void dispose() {
    liftFx?.removeFromParent();
    scaleFx?.removeFromParent();
    card.removeFromParent();
  }
}
