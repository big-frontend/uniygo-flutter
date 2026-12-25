import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duel_room3/field/components/slot/slot_label.dart';
import 'package:duel_room3/field/components/slot/slot_label_painter.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import '../../models/field_layout.dart';
import '../zone/zone_paint.dart';
import '../card/texture_plane_component.dart';

/// 卡位描边的世界厚度（见 `ZoneGridComponent` 的说明：亚像素观感）。
const double zoneFrameThickness = 0.006;

/// 卡位填充比地板亮多少（设计稿实测 ≈1.08）。
const double zoneSlotFillGain = 1.08;

int zoneLerp8(int a, int b, double t) =>
    (a + (b - a) * t).round().clamp(0, 255);
final double zoneVignetteRadius = () {
  final hw = Field3DLayout.fieldW / 2;
  final hd = Field3DLayout.fieldD / 2;
  return math.sqrt(hw * hw + hd * hd);
}();

/// 暗角系数：卡位贴片按**场地中心色**绘制，这里按槽位到中心的距离把
/// 四角压暗，使其与地板渐变逐点对齐。
///
/// 不这么做的话，四角的卡位会在暗掉的地板上亮成一块块方块——设计稿
/// 的场地是「一片灯照不均的平面」，不是「一块块独立面板」。
///
/// 卡位额外乘 [zoneSlotFillGain]：设计稿卡位比地板略亮 8%。侧区面板
/// **不乘**——实测侧区面板内 (16,43,67) 与同高度地板同色，乘了会亮
/// 成一块贴片。
ui.Color zoneVignetteTint(ZoneSlot3D slot) {
  final dist = math.sqrt(
    slot.center.x * slot.center.x + slot.center.z * slot.center.z,
  );
  final d = (dist / zoneVignetteRadius).clamp(0.0, 1.0);
  final gain = slot.isSideZone ? 1.0 : zoneSlotFillGain;
  // fieldFloor 的 (r,g,b) 与 fieldFloorEdge 逐通道插值后，再除以中心色
  // 得到乘到贴图上的系数。
  int channel(int center, int edge) =>
      ((center + (edge - center) * d) / center * 255 * gain).round().clamp(
        0,
        255,
      );
  return ui.Color.fromRGBO(
    channel(0x13, 0x08),
    channel(0x2E, 0x19),
    channel(0x4B, 0x27),
    1,
  );
}
// ───────────────────────── 卡位边框几何 ─────────────────────────

/// 闭合方框：4 条贴地细长四边形（16 顶点 / 24 索引 / 单次 draw call）。
///
/// 为什么不用贴图描边：卡位贴图 192×279 缩到屏幕上约 60×90 时，2px
/// 的描边在双线性采样下会被**整条跳过**——macOS/Metal 实测表现为断续
/// 的竖直虚线、上下两边完全消失（Web 端因为画幅大、缩小倍数小才勉强
/// 成线）。几何体的光栅化不经过纹理过滤，任何距离都是闭合的。
Mesh zoneFrameMesh(
  Vector2 footprint,
  Material material, {
  double thickness = zoneFrameThickness,
}) {
  final hw = footprint.x / 2;
  final hd = footprint.y / 2;
  final t = thickness;

  // 每条边给出 (x0, x1, z0, z1)，统一按 PlaneMesh 的绕序
  // (x0,z0) → (x1,z0) → (x1,z1) → (x0,z1) 生成两个三角形。
  final edges = <(double, double, double, double)>[
    (-hw, hw, -hd, -hd + t), // 后
    (-hw, hw, hd - t, hd), // 前
    (-hw, -hw + t, -hd + t, hd - t), // 左
    (hw - t, hw, -hd + t, hd - t), // 右
  ];

  final vertices = <Vertex>[];
  final indices = <int>[];
  for (final (x0, x1, z0, z1) in edges) {
    final base = vertices.length;
    vertices.addAll([
      Vertex(
        position: Vector3(x0, 0, z0),
        texCoord: Vector2(0, 0),
        normal: Vector3(0, 1, 0),
      ),
      Vertex(
        position: Vector3(x1, 0, z0),
        texCoord: Vector2(1, 0),
        normal: Vector3(0, 1, 0),
      ),
      Vertex(
        position: Vector3(x1, 0, z1),
        texCoord: Vector2(1, 1),
        normal: Vector3(0, 1, 0),
      ),
      Vertex(
        position: Vector3(x0, 0, z1),
        texCoord: Vector2(0, 1),
        normal: Vector3(0, 1, 0),
      ),
    ]);
    indices.addAll([base, base + 1, base + 2, base + 2, base + 3, base]);
  }

  return Mesh()..addSurface(
    Surface(
      vertices: vertices,
      indices: indices,
      material: material,
      calculateNormals: false,
    ),
  );
}

ui.Color zoneBorderColor(ZoneSlot3D slot) =>
    ui.Color.lerp(const ui.Color(0xff172339), ArenaArt.accent(slot), .65)!;

Future<ui.Image> paintZoneSlot(ZoneSlot3D slot) async {
  final width = zoneSlotTextureWidth(slot).toInt();
  final height = zoneSlotTextureHeight.toInt();
  final recorder = ui.PictureRecorder();
  ArenaArt.socket(
    ui.Canvas(recorder),
    ui.Size(width.toDouble(), height.toDouble()),
    slot,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

/// 卡位填充贴图的像素宽（侧区面板比卡位宽，与 0.84/0.62 的世界比例一致）。
double zoneSlotTextureWidth(ZoneSlot3D slot) => slot.isSideZone ? 260 : 192;

/// 卡位填充贴图的像素高（所有槽位同一张比例）。
const double zoneSlotTextureHeight = 279;

/// 单个卡槽（场地上的一个格位）。
///
/// 三块贴地平面 + 一圈几何边框。**不复用 GroundPanelComponent**：试过两版
/// （每实例材质 / 共用材质）都会出现整格渲染成黑色，原因未定位；这里用
/// 显式网格 + 显式材质，是验证过能正常渲染的写法。
class SlotComponent extends Component3D {
  SlotComponent({
    required this.slot,
    required Texture fillTexture,
    super.position,
  }) : _fillMaterial = UnlitMaterial(
         albedoTexture: fillTexture,
         albedoColor: zoneVignetteTint(slot),
       ),
       _frameMaterial = UnlitMaterial(albedoColor: zoneBorderColor(slot));

  final ZoneSlot3D slot;

  final UnlitMaterial _fillMaterial;
  final UnlitMaterial _frameMaterial;

  late final TexturePlaneComponent _labelPlane;

  SlotHighlight _highlight = SlotHighlight.none;
  double _pulse = 0;

  SlotHighlight get highlight => _highlight;

  set highlight(SlotHighlight value) {
    if (value == _highlight) return;
    _highlight = value;
    _apply(0);
  }

  void updateFillTexture(Texture texture) =>
      _fillMaterial.albedoTexture = texture;

  @override
  void onHotReload() {
    super.onHotReload();
    if (!isLoaded) return;
    _apply(0);
    // 短码是程序化烘焙的贴图：热重载只换方法体不会重画，这里自行重烘。
    _labelPlane.reload();
  }

  @override
  Future<void> onLoad() async {
    final footprint = Field3DLayout.slotFootprint(slot);
    await add(
      MeshComponent(
        mesh: PlaneMesh(size: footprint, material: _fillMaterial),
        position: Vector3(slot.center.x, 0.006, slot.center.z),
      ),
    );
    await add(
      MeshComponent(
        mesh: zoneFrameMesh(footprint, _frameMaterial),
        position: Vector3(slot.center.x, 0.0068, slot.center.z),
      ),
    );
    _labelPlane =
        TexturePlaneComponent(
          size: Vector2(
            SlotLabelPainter.worldWidth,
            SlotLabelPainter.worldHeight,
          ),
          position: Vector3(
            slot.center.x,
            SlotLabelPainter.worldY,
            slot.center.z,
          ),
        )..show(
          () async => ImageTexture.create(
            await SlotLabelPainter.paint(slotLabelOf(slot)),
          ),
        );
    await add(_labelPlane);
    _apply(0);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (_highlight == SlotHighlight.none) return;
    _pulse += dt;
    _apply(0.5 + 0.5 * math.sin(_pulse * 5.5));
  }

  void _apply(double wave) {
    if (_highlight == SlotHighlight.none) {
      _fillMaterial.albedoColor = zoneVignetteTint(slot);
      _frameMaterial.albedoColor = zoneBorderColor(slot);
      return;
    }
    final glow = _highlightColors[_highlight]!;
    final base = zoneVignetteTint(slot);
    final k = 0.32 + 0.50 * wave;
    _fillMaterial.albedoColor = ui.Color.fromRGBO(
      zoneLerp8((base.r * 255).round(), (glow.r * 255).round(), k),
      zoneLerp8((base.g * 255).round(), (glow.g * 255).round(), k),
      zoneLerp8((base.b * 255).round(), (glow.b * 255).round(), k),
      1,
    );
    _frameMaterial.albedoColor = ui.Color.fromRGBO(
      zoneLerp8((glow.r * 255).round(), 255, wave * 0.6),
      zoneLerp8((glow.g * 255).round(), 255, wave * 0.6),
      zoneLerp8((glow.b * 255).round(), 255, wave * 0.6),
      1,
    );
  }

  static const _highlightColors = {
    SlotHighlight.selectable: CyberPalette.cyan,
    SlotHighlight.checked: CyberPalette.acid,
    SlotHighlight.placeTarget: CyberPalette.magenta,
  };
}
