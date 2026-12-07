import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import '../../models/field_layout.dart';
import '../../util/glow_paint.dart';
import '../texture_plane_component.dart';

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

ui.Color zoneBorderColor(ZoneSlot3D slot) {
  final self = slot.side == FieldSide.self;
  return switch (slot.role) {
    ZoneRole.monster =>
      self ? CyberPalette.fieldRowSelfM : CyberPalette.fieldRowOppM,
    ZoneRole.spellTrap =>
      self ? CyberPalette.fieldRowSelfSt : CyberPalette.fieldRowOppSt,
    ZoneRole.extraMonster => CyberPalette.fieldRowEmz,
    ZoneRole.fieldSpell => CyberPalette.fieldSideField,
    ZoneRole.grave ||
    ZoneRole.banish ||
    ZoneRole.extra => CyberPalette.fieldSidePanel,
    ZoneRole.deck => CyberPalette.fieldSideDeck,
  };
}

/// 卡位填充贴片（**不含描边**——描边由 [_frameMesh] 几何体负责）。
///
/// 填充用与地板完全相同的 fieldFloor，正常状态下与场地融为一体，只在
/// 高亮时被 albedoColor 染色。这样既复刻了设计稿「卡位只靠描边读形状」
/// 的观感，又保留了按槽位高亮的接口。
Future<ui.Image> paintZoneSlot(ZoneSlot3D slot) async {
  // 贴图比例必须与世界尺寸一致（卡位 0.62/0.90、侧区 0.84/0.90），
  // 否则面板里的文字会被拉伸。
  final width = zoneSlotTextureWidth(slot).toInt();
  const height = 279;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final w = width.toDouble();
  final h = height.toDouble();

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w, h),
    ui.Paint()..color = CyberPalette.fieldFloor,
  );

  // 卡位内沿的柔光。描边本身是独立的不透明几何体，贴图这边只能往**内**
  // 补一圈衰减光；投影回来正好是设计稿卡位框外那层 2~3px 的霓虹余晖。
  // 模糊进来的那一半落在贴图外，被纹理边界裁掉，所以只需要画四条边线。
  final glowColor = zoneBorderColor(slot);
  for (final (a, b) in [
    (ui.Offset(0, 0), ui.Offset(w, 0)),
    (ui.Offset(0, h), ui.Offset(w, h)),
    (ui.Offset(0, 0), ui.Offset(0, h)),
    (ui.Offset(w, 0), ui.Offset(w, h)),
  ]) {
    bloomLine(
      canvas,
      a,
      b,
      color: glowColor,
      width: 1.0,
      sigma: 1.0,
      alpha: 0.22,
    );
  }

  // 卡槽短码不画进这张底纹：它由 [SlotLabelPainter] 单独烘成透明贴片，
  // 贴在填充上方、卡牌下方。这样高亮染色和四角暗角不会把字染花，
  // 放卡后也会被卡图完整盖住。

  return recorder.endRecording().toImage(width, height);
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

/// 卡槽中心印在场地垫上的简短标识（玩家向，正式版常驻）。
///
/// 只保留最省空间的短码：`M1..M5`（怪兽区）、`ST1..ST5`（魔陷区）、
/// `DECK` / `EXTRA` / `GRAVE` / `BANISH` / `FIELD`、`EMZ1` / `EMZ2`。
/// 标识是**贴地**的，远低于卡牌底面，放卡后会被卡图自然盖住。
class SlotLabel {
  const SlotLabel({required this.code, required this.accentArgb});

  /// 短码，如 `M1`、`ST2`、`DECK`。
  final String code;

  /// 强调色（ARGB int）：我方青、对方品红、EMZ 酸绿。
  final int accentArgb;
}

/// 我方强调色（与 `CyberPalette.cyan` 同值，此处用 int 保持纯 Dart）。
const int _selfAccent = 0xFF22E6FF;

/// 对方强调色（与 `CyberPalette.fieldRowOppSt` 同值）。
const int _oppAccent = 0xFFFF2E88;

/// 额外怪兽区强调色（与 `CyberPalette.fieldRowEmz` 同值）。
const int _emzAccent = 0xFFD7FF3E;

/// 卡槽 → 场地垫标识。
///
/// 编号语义与场地一致：我方从屏幕左到右 `M1..M5`，对方是点对称的
/// `M5..M1`（见 [Field3DLayout.buildSlots]）。EMZ 双方共用，只按左右编号。
SlotLabel slotLabelOf(ZoneSlot3D slot) {
  final self = slot.side == FieldSide.self;
  final accent = self ? _selfAccent : _oppAccent;

  return switch (slot.role) {
    ZoneRole.monster => SlotLabel(
      code: 'M${_zoneNumber(slot.label)}',
      accentArgb: accent,
    ),
    ZoneRole.spellTrap => SlotLabel(
      code: 'ST${_zoneNumber(slot.label)}',
      accentArgb: accent,
    ),
    ZoneRole.extraMonster => SlotLabel(
      // EMZ 的 label 是 `emz_1` / `emz_2`，后缀直接就是槽号。
      code: 'EMZ${slot.label.endsWith('_2') ? 2 : 1}',
      accentArgb: _emzAccent,
    ),
    ZoneRole.deck => SlotLabel(code: 'DECK', accentArgb: accent),
    ZoneRole.extra => SlotLabel(code: 'EXTRA', accentArgb: accent),
    ZoneRole.grave => SlotLabel(code: 'GRAVE', accentArgb: accent),
    ZoneRole.banish => SlotLabel(code: 'BANISH', accentArgb: accent),
    ZoneRole.fieldSpell => SlotLabel(code: 'FIELD', accentArgb: accent),
  };
}

/// 从槽位 label 末段解析卡槽号（`self_m_0` → 1、`opp_st_4` → 5）。
///
/// `buildSlots` 里对方行的编号本身就是逆序的（`opp_m_4` 在最左），
/// 所以这里只需要「后缀 + 1」，不要再按 side 翻转。
int _zoneNumber(String label) {
  final i = label.lastIndexOf('_');
  if (i < 0) return 0;
  final n = int.tryParse(label.substring(i + 1)) ?? 0;
  return n + 1;
}

/// 把卡槽短码画成**透明底**贴图，由 [SlotComponent] 自己烘焙并贴在场地垫上。
///
/// 只用 `dart:ui` 的 Canvas/Paragraph，不依赖 flame，纹理烘焙一次后
/// 整场复用。标识是玩家向的场地印刷字：字号按世界尺寸反算，透视压扁后
/// 仍能读出 `M1` / `ST2` / `BANISH`。
abstract final class SlotLabelPainter {
  /// 贴图像素尺寸（宽高比 = [worldWidth] / [worldHeight]）。
  static const int textureWidth = 300;
  static const int textureHeight = 110;

  /// 标识贴片的世界尺寸（宽 × 高）。
  static const double worldWidth = 0.60;
  static const double worldHeight = 0.22;

  /// 标识离地高度：高于卡位填充与边框，又远低于卡牌底面。
  static const double worldY = 0.0075;

  /// 烘焙一张短码贴图。
  static Future<ui.Image> paint(SlotLabel label) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = ui.Color(label.accentArgb);

    final builder =
        ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.center,
            fontSize: 64,
            fontWeight: ui.FontWeight.w700,
            fontFamily: 'monospace',
            maxLines: 1,
          ),
        )..pushStyle(
          ui.TextStyle(
            color: accent.withValues(alpha: 0.86),
            letterSpacing: 2,
            shadows: [
              ui.Shadow(color: accent.withValues(alpha: 0.38), blurRadius: 10),
            ],
          ),
        );
    builder.addText(label.code);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: textureWidth.toDouble()));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(0, (textureHeight - paragraph.height) / 2),
    );

    return recorder.endRecording().toImage(textureWidth, textureHeight);
  }
}
