import 'package:duel_room3/field/fx/lp/plate_key.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/resources.dart';

/// 单侧牌面的运行时状态（只给本文件用）。
class LpPlate {
  LpPlate({required this.player, required this.mesh, required this.material});

  final int player;
  final MeshComponent mesh;
  final UnlitMaterial material;

  /// 当前要显示的贴图键（烘焙中时也已经指向目标键）。
  PlateKey? key;

  /// 贴图是否已挂上：没挂上时牌面保持全透明，避免先闪一帧白块。
  bool textureReady = false;

  /// 是否可见：update 里据此避免每帧重复写材质/缩放。
  bool visible = false;
}
