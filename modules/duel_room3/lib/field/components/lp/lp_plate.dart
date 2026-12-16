import 'package:flame_3d/components.dart';
import 'package:flame_3d/resources.dart';

import 'plate_key.dart';

/// 单张 LP toast 牌面的运行时状态。
class LpPlate {
  LpPlate({required this.mesh, required this.material});

  final MeshComponent mesh;
  final UnlitMaterial material;

  /// 当前要显示的贴图键（烘焙中时也已经指向目标键）。
  PlateKey? key;

  /// 贴图是否已挂上：没挂上时牌面保持全透明，避免先闪一帧白块。
  bool textureReady = false;

  /// 是否可见：update 里据此避免每帧重复写材质/缩放。
  bool visible = false;
}
