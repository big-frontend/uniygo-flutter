import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

/// 平铺在地面上的**程序化烘焙面板**基类。
///
/// 场地里的导轨 / 名牌 / 倒计时 / 氛围底板都是这一种东西：一块躺在 XZ
/// 平面上（PlaneMesh 的原生姿态，法线 +Y）、贴图由 Canvas 画出来、内容变
/// 了要重烘。这里只收敛这件事：
///
/// - **尺寸**：设计 px × [worldPerDesignPx] → 世界尺寸；
/// - **贴图生命周期**：markDirty → toImage → ImageTexture，热重载自动标脏；
///   构造函数里那一次烘焙是同步发起的，异步完成后再挂到材质上。
///
/// 子类只实现 [paintComponent]（画布坐标 = 设计 px，左上角原点）。
///
/// 刻意不做的：
/// - 朝向参数：目前所有实例都平铺；竖直/随父节点摆的姿态各有各的写法，
///   硬塞进基类只会让朝向和父级旋转互相打架；
/// - resize / 共用贴图 / 染色：这些需求对应的组件（手牌卡、卡槽）都已
///   回到各自实现，基类不再保留用不到的入口。
class GroundPanelComponent extends Component3D {
  GroundPanelComponent({
    required this.designWidth,
    required this.designHeight,
    required this.worldPerDesignPx,
    this.pixelRatio = 2,
    super.position,
  });

  /// 纹理对应的设计画布宽（设计 px）。
  final double designWidth;

  /// 纹理对应的设计画布高（设计 px）。
  final double designHeight;

  /// 1 设计 px 对应多少世界单位。
  final double worldPerDesignPx;

  /// 烘焙倍率：贴图像素 = 设计 px × [pixelRatio]。
  final double pixelRatio;

  /// 面板世界宽 / 高。
  double get worldWidth => designWidth * worldPerDesignPx;
  double get worldHeight => designHeight * worldPerDesignPx;

  final UnlitMaterial _material = UnlitMaterial();
  late MeshComponent _quad;
  bool _dirty = true;
  bool _baking = false;
  int _bakeSeq = 0;

  /// 整块染色（伤害/回复等瞬时反馈用）：乘在贴图上，白色 = 原色。
  ///
  /// 只改材质的 albedoColor，不重烘焙纹理，所以可以逐帧动画。
  set tint(ui.Color value) {
    _material.albedoColor = value;
  }

  /// 标记下一帧重烘焙。
  void markDirty() => _dirty = true;

  /// 子类覆写：把内容画到 canvas（坐标 = 设计 px，左上角原点）。
  void paintComponent(ui.Canvas canvas, ui.Size size) {}

  @override
  Future<void> onLoad() async {
    _dirty = false;
    _bake();
    _quad = MeshComponent(
      mesh: PlaneMesh(
        size: Vector2(worldWidth, worldHeight),
        material: _material,
      ),
      position: Vector3.zero(),
    );
    await add(_quad);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_dirty || _baking) return;
    _dirty = false;
    _bake();
  }

  @override
  void onHotReload() {
    super.onHotReload();
    markDirty();
  }

  void _bake() {
    final ratio = pixelRatio <= 0 ? 1.0 : pixelRatio;
    final w = (designWidth * ratio).ceil().clamp(1, 8192);
    final h = (designHeight * ratio).ceil().clamp(1, 8192);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(ratio, ratio);
    paintComponent(canvas, ui.Size(designWidth, designHeight));
    final picture = recorder.endRecording();
    final seq = ++_bakeSeq;
    _baking = true;
    picture
        .toImage(w, h)
        .then((image) async {
          try {
            if (seq != _bakeSeq) return;
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (bytes == null || seq != _bakeSeq) return;
            _material.albedoTexture = ImageTexture(
              bytes,
              width: image.width,
              height: image.height,
            );
          } finally {
            image.dispose();
          }
        })
        .catchError((Object _) {})
        .whenComplete(() {
          picture.dispose();
          if (seq == _bakeSeq) _baking = false;
        });
  }
}
