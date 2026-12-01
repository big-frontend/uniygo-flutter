import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_palette.dart';
import '../models/field_layout.dart';

/// 单个槽位的两块材质：填充贴片 + 边框网格。
typedef _SlotMaterials = ({UnlitMaterial fill, UnlitMaterial frame});

/// 决斗场地：设计稿 F00 / F14 的 5 行 × 7 列世界等宽网格。
///
/// 视觉分层（全部贴地、无厚度）：
/// - 底图：深蓝地板 + 青网格 + 行色带（品红/紫/酸绿/青/品红）+ 中线
/// - 卡位：格内 62%×90% 的霓虹方框（**几何体**）+ 一层渐变压暗填充
/// - 侧区：整格内缩面板，带「对方卡组 / GRAVE / BANISH」等标签
///
/// 旧实现是 32 块凸起方砖 + 流动微光；设计稿改为连续场地 + 细描边，
/// 这里用地板纹理 + 每槽「填充贴片 + 边框网格」实现，保持按槽位高亮的
/// 接口不变。
class ZoneGridComponent extends Component3D {
  ZoneGridComponent({required this.slots})
    : _slotByKey = {
        for (final slot in slots)
          for (final key in slot.slotKeys) key: slot,
      };

  final List<ZoneSlot3D> slots;

  /// 区域 key（controller_zone_sequence）→ 槽位（与 StandeeController
  /// 同构；EMZ 携带双方两个 key）。setSlotHighlight 先翻译成 slot.id，
  /// 否则对方侧 EMZ key 的高亮静默不亮（update 只按 slot.id 查表）。
  final Map<String, ZoneSlot3D> _slotByKey;

  /// 每个槽位两块材质：填充贴片 + 边框网格，高亮时同时提亮。
  final Map<String, _SlotMaterials> _materials = {};

  /// 每个槽位填充贴片的基础色（暗角系数，见 [_vignetteTint]）。
  /// 贴图本身按场地中心色绘制，靠这层 albedoColor 把四角压暗。
  final Map<String, ui.Color> _baseTint = {};
  final Map<String, SlotHighlight> _highlights = {};
  double _pulse = 0;

  /// 卡位描边的世界厚度。
  ///
  /// 设计稿 F00 的卡位描边是**亚像素**的：沿 y=620 横切，峰值只到
  /// (155,50,116)、相邻像素 (108,40,91)，积分覆盖 ≈1 个设计像素。
  /// 0.014 在真机上光栅化成 2 个物理像素的实心亮线（剖面是硬边
  /// (10,30,47)→(255,46,136)），积分亮度是设计稿的 2 倍，整块场地
  /// 因此比设计稿「扎眼」。
  /// 折算：场地在屏上约 1520 物理像素宽 = 7 世界单位 ⇒ 1 物理像素
  /// ≈ 0.0046；取 0.006（≈1.3 物理像素）让光栅化自然产生一档
  /// 抗锯齿，接近设计稿的亚像素观感。
  static const double _frameThickness = 0.006;

  /// 卡位填充比地板亮多少。
  ///
  /// 设计稿 F00 实测：品红行格内 (20,45,73)、同排缝隙 (16,41,69)，
  /// 比值 ≈ 1.08。卡位比地板**略亮一点**是设计稿的真实观感，完全同色
  /// 会让场地显得塌、格子读不出来。
  static const double _slotFillGain = 1.08;

  /// 行分隔双线之间的间距（贴图 px）。
  ///
  /// 设计稿 9px / 每行 114.8px × 每行 200 贴图 px ≈ 16。
  static const double _rowBandGap = 16;

  static const _highlightColors = {
    SlotHighlight.selectable: CyberPalette.cyan,
    SlotHighlight.checked: CyberPalette.acid,
    SlotHighlight.placeTarget: CyberPalette.magenta,
  };

  @override
  Future<void> onLoad() async {
    await add(
      MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(Field3DLayout.fieldW, Field3DLayout.fieldD),
          material: UnlitMaterial(
            albedoTexture: await ImageTexture.create(_paintField()),
          ),
        ),
        position: Vector3(0, 0, 0),
      ),
    );

    // 同角色卡位共用纹理（4 套）。侧区/EMZ 的贴片只有「地板色 + 内沿柔光」，
    // 柔光色由 role 决定，所以同 role 也能共用（各 5 套 / 1 套）。
    final cache = <String, Texture>{};
    for (final slot in slots) {
      final key = _textureKey(slot);
      final texture = cache[key] ??= await ImageTexture.create(
        _paintSlot(slot),
      );
      final footprint = Field3DLayout.slotFootprint(slot);
      final fillMaterial = UnlitMaterial(albedoTexture: texture);
      // 边框用 1×1 白纹理 × albedoColor，不含任何细线，缩小时不会消失。
      final frameMaterial = UnlitMaterial(albedoColor: _borderColor(slot));
      _materials[slot.id] = (fill: fillMaterial, frame: frameMaterial);
      _baseTint[slot.id] = _vignetteTint(slot);

      await add(
        MeshComponent(
          mesh: PlaneMesh(size: footprint, material: fillMaterial),
          // 抬高 6mm，避免与地板纹理 z-fighting。
          position: Vector3(slot.center.x, 0.006, slot.center.z),
        ),
      );
      await add(
        MeshComponent(
          mesh: _frameMesh(footprint, frameMaterial),
          // 比填充再高 0.8mm：同深度会与填充贴片 z-fighting。
          position: Vector3(slot.center.x, 0.0068, slot.center.z),
        ),
      );
    }
  }

  String _textureKey(ZoneSlot3D slot) {
    // 贴片内容只由 [_borderColor] 决定（内沿柔光的颜色），所以 key 只要能
    // 区分出柔光色即可，不必细到单个槽位。
    if (slot.isSideZone) return 'side:${slot.role.name}';
    if (slot.role == ZoneRole.extraMonster) return 'emz';
    return 'card:${slot.role.name}:${slot.side.name}';
  }

  /// 设置某槽位的高亮态。接受区域 key（controller_zone_sequence，
  /// EMZ 双方 key 都可）或 slot.id/label；内部统一翻译为 slot.id。
  void setSlotHighlight(String key, SlotHighlight highlight) {
    final id = _slotByKey[key]?.id ?? key;
    if (highlight == SlotHighlight.none) {
      _highlights.remove(id);
    } else {
      _highlights[id] = highlight;
    }
  }

  /// 某槽位当前的高亮态（测试/调试用）。
  SlotHighlight highlightOf(String key) {
    final id = _slotByKey[key]?.id ?? key;
    return _highlights[id] ?? SlotHighlight.none;
  }

  /// 清掉全部高亮。
  void clearHighlights() => _highlights.clear();

  @override
  void update(double dt) {
    _pulse += dt;
    final wave = 0.5 + 0.5 * math.sin(_pulse * 5.5);
    for (final slot in slots) {
      final materials = _materials[slot.id];
      if (materials == null) continue;
      final highlight = _highlights[slot.id];
      final tint = _baseTint[slot.id] ?? const ui.Color(0xFFFFFFFF);
      if (highlight == null) {
        materials.fill.albedoColor = tint;
        materials.frame.albedoColor = _borderColor(slot);
        continue;
      }
      // 白 → 高亮色：保留贴片本身的行色，同时明显提亮（仍乘暗角系数，
      // 否则边角的槽位一高亮就比周围亮一大截）。
      final glow = _highlightColors[highlight]!;
      final k = 0.32 + 0.50 * wave;
      materials.fill.albedoColor = ui.Color.fromRGBO(
        _lerp8((tint.r * 255).round(), (glow.r * 255).round(), k),
        _lerp8((tint.g * 255).round(), (glow.g * 255).round(), k),
        _lerp8((tint.b * 255).round(), (glow.b * 255).round(), k),
        1,
      );
      materials.frame.albedoColor = ui.Color.fromRGBO(
        _lerp8((glow.r * 255).round(), 255, wave * 0.6),
        _lerp8((glow.g * 255).round(), 255, wave * 0.6),
        _lerp8((glow.b * 255).round(), 255, wave * 0.6),
        1,
      );
    }
  }

  static int _lerp8(int a, int b, double t) =>
      (a + (b - a) * t).round().clamp(0, 255);

  // ───────────────────────── 暗角 ─────────────────────────

  /// 场地四角到中心的距离（世界单位）= √((7/2)² + (5/2)²)。
  static final double _vignetteRadius = () {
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
  /// 卡位额外乘 [_slotFillGain]：设计稿卡位比地板略亮 8%。侧区面板
  /// **不乘**——实测侧区面板内 (16,43,67) 与同高度地板同色，乘了会亮
  /// 成一块贴片。
  static ui.Color _vignetteTint(ZoneSlot3D slot) {
    final dist = math.sqrt(
      slot.center.x * slot.center.x + slot.center.z * slot.center.z,
    );
    final d = (dist / _vignetteRadius).clamp(0.0, 1.0);
    final gain = slot.isSideZone ? 1.0 : _slotFillGain;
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
  static Mesh _frameMesh(
    Vector2 footprint,
    Material material, {
    double thickness = _frameThickness,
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

  // ───────────────────────── 贴图绘制 ─────────────────────────

  /// 霓虹线的柔光底衬（加色混合 + 窄高斯）。
  ///
  /// 设计稿的场地线**几乎是锐利的**：强青线峰值 414，正下方 1px 就掉到
  /// 176，再下一像素已经回到背景 132-140——只有**一档抗锯齿**的衰减，
  /// 没有那种外扩的光晕（早期把相邻的暗线误读成了 halo，按 sigma 2.4
  /// 加了一圈，实测衰减宽度直接翻倍，比设计稿还软）。
  ///
  /// 所以这里只补「设计稿有、实机没有」的那一档：贴图直接光栅化出来的
  /// 线是硬边（峰值旁边就是背景），补一个 sigma≈1px 的窄晕，正好等效于
  /// 设计稿的抗锯齿。运行时零开销，不需要后处理 pass。
  static void _bloomLine(
    ui.Canvas canvas,
    ui.Offset a,
    ui.Offset b, {
    required ui.Color color,
    double width = 1.2,
    double sigma = 1.05,
    double alpha = 0.32,
    ui.Shader? shader,
  }) {
    final paint = ui.Paint()
      ..strokeWidth = width * 2.2
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma)
      ..blendMode = ui.BlendMode.plus;
    if (shader != null) {
      paint.shader = shader;
    } else {
      paint.color = color.withValues(alpha: alpha);
    }
    canvas.drawLine(a, b, paint);
  }

  /// 场地底图：1400×1000 = 7:5，1 世界单位 = 200px。
  ///
  /// 设计稿 F00 的关键特征：**场地是平的**——卡位内外同色（实测卡位内
  /// (16,44,67)、缝隙 (15,44,69)，肉眼不可分），卡位完全靠霓虹描边读出
  /// 形状。任何「面板提亮」都会把场地画成一堆凸起的方块，所以这里只画
  /// 线、不画块。
  static ui.Image _paintField({int width = 1400, int height = 1000}) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final w = width.toDouble();
    final h = height.toDouble();

    // 暗角：中心提亮、四角压暗（F00 实测 (19,46,75) → (8,25,39)）。
    // 半径取到四角，卡位贴片用同一函数算系数（见 [_vignetteTint]）。
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, w, h),
      ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(w / 2, h / 2),
          math.sqrt(w * w + h * h) / 2,
          [CyberPalette.fieldFloor, CyberPalette.fieldFloorEdge],
        ),
    );

    // 竖向分隔线（7 列世界等宽）。设计稿 F00 实测：列缝处 (14,43,63) vs
    // 槽内 (12,37,60)——只是一道几乎看不见的青色余晖。之前按 F14 示意线
    // 的 0.42α 画（实机 (21,118,142)），整块场地因此呈「格子布」感，
    // 与设计稿的平涂观感差很远，这里压到 0.03α。
    final gridPaint = ui.Paint()
      ..color = CyberPalette.fieldLine.withValues(alpha: 0.03)
      ..strokeWidth = 1.6;
    for (var i = 1; i < Field3DLayout.cols; i++) {
      final x = w * i / Field3DLayout.cols;
      canvas.drawLine(ui.Offset(x, 0), ui.Offset(x, h), gridPaint);
    }

    // 行色带：设计稿在每个行边界画**两条**线——上一条是上一行的收边色
    // （y=191 品红 (139,55,122)），下一条是下一行的起边色（y=201 紫
    // (105,78,192)），间距约 9 个设计 px。列缝处（无卡位描边的 x）同样
    // 能看到这两条，说明它们是贯穿整块场地的行分隔，不是卡位边框。
    // 只画一条会让 5 行糊成一整块，设计稿的分行感就丢了。
    //
    // 线宽：贴图 1400px 对应场地 1520 物理像素（≈1.09 倍），设计稿的行
    // 分隔线是 1 个设计像素（≈1.2 物理像素）的亚像素线，所以这里取
    // 1.2 贴图像素而不是 2.0——2.0 会光栅化成 2 个物理像素的实心亮线。
    void band(double y, ui.Color color) {
      _bloomLine(canvas, ui.Offset(0, y), ui.Offset(w, y), color: color);
      canvas.drawLine(
        ui.Offset(0, y),
        ui.Offset(w, y),
        ui.Paint()
          ..strokeWidth = 1.2
          ..color = color,
      );
    }

    for (var row = 1; row < Field3DLayout.rows; row++) {
      final y = h * row / Field3DLayout.rows;
      band(y, _rowAccent(row - 1));
      band(y + _rowBandGap, _rowAccent(row));
    }
    // 上下外沿各取本行色（内缩 5px，让外框的青色轮廓线单独露出来）。
    band(5, _rowAccent(0));
    band(h - 5, _rowAccent(Field3DLayout.rows - 1));

    // 外框：设计稿不是一圈等亮的边框，而是「前亮后暗」的渐隐轮廓——
    // 左右两条边从底部 0.68α 渐隐到顶部 0.15α（实测 y=500 (28,162,191)、
    // y=350 (21,86,112)、y=200 (15,59,82) 的同一条线），上下两条边是暗
    // 一档的常亮线（顶部 (17,72,96) / 底部 (17,68,91)）。
    // 之前按 0.28α 画成等亮矩形，整块场地像一张桌垫。
    final sidePaint = ui.Paint()
      ..strokeWidth = 2.0
      ..shader = ui.Gradient.linear(ui.Offset(0, h), ui.Offset(0, 0), [
        CyberPalette.fieldLine.withValues(alpha: 0.68),
        CyberPalette.fieldLine.withValues(alpha: 0.15),
      ]);
    // 左右立边的柔光：同一段渐变压掉一档 alpha，宽度×3.2 由 _bloomLine 给。
    final sideGlow = ui.Gradient.linear(ui.Offset(0, h), ui.Offset(0, 0), [
      CyberPalette.fieldLine.withValues(alpha: 0.20),
      CyberPalette.fieldLine.withValues(alpha: 0.04),
    ]);
    _bloomLine(
      canvas,
      ui.Offset(1, 0),
      ui.Offset(1, h),
      color: CyberPalette.fieldLine,
      width: 2.0,
      shader: sideGlow,
    );
    _bloomLine(
      canvas,
      ui.Offset(w - 1, 0),
      ui.Offset(w - 1, h),
      color: CyberPalette.fieldLine,
      width: 2.0,
      shader: sideGlow,
    );
    canvas.drawLine(ui.Offset(1, 0), ui.Offset(1, h), sidePaint);
    canvas.drawLine(ui.Offset(w - 1, 0), ui.Offset(w - 1, h), sidePaint);

    final edgePaint = ui.Paint()
      ..strokeWidth = 2.0
      ..color = CyberPalette.fieldLine.withValues(alpha: 0.24);
    _bloomLine(
      canvas,
      ui.Offset(0, 1),
      ui.Offset(w, 1),
      color: CyberPalette.fieldLine,
      width: 2.0,
      alpha: 0.12,
    );
    canvas.drawLine(ui.Offset(0, 1), ui.Offset(w, 1), edgePaint);
    edgePaint.color = CyberPalette.fieldLine.withValues(alpha: 0.30);
    _bloomLine(
      canvas,
      ui.Offset(0, h - 1),
      ui.Offset(w, h - 1),
      color: CyberPalette.fieldLine,
      width: 2.0,
      alpha: 0.14,
    );
    canvas.drawLine(ui.Offset(0, h - 1), ui.Offset(w, h - 1), edgePaint);

    return recorder.endRecording().toImageSync(width, height);
  }

  static ui.Color _rowAccent(int row) => switch (row) {
    0 => CyberPalette.fieldRowOppSt,
    1 => CyberPalette.fieldRowOppM,
    2 => CyberPalette.fieldRowEmz,
    3 => CyberPalette.fieldRowSelfM,
    _ => CyberPalette.fieldRowSelfSt,
  };

  /// 边框色：怪兽/魔陷按阵营取行色，EMZ 酸绿；侧区按**用途**取色
  /// （见 [CyberPalette.fieldSideDeck] 注释：F00 实测敌我同色）。
  static ui.Color _borderColor(ZoneSlot3D slot) {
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
  static ui.Image _paintSlot(ZoneSlot3D slot) {
    final side = slot.isSideZone;
    // 贴图比例必须与世界尺寸一致（卡位 0.62/0.90、侧区 0.84/0.90），
    // 否则面板里的文字会被拉伸。
    final width = side ? 260 : 192;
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
    final glowColor = _borderColor(slot);
    for (final (a, b) in [
      (ui.Offset(0, 0), ui.Offset(w, 0)),
      (ui.Offset(0, h), ui.Offset(w, h)),
      (ui.Offset(0, 0), ui.Offset(0, h)),
      (ui.Offset(w, 0), ui.Offset(w, h)),
    ]) {
      _bloomLine(
        canvas,
        a,
        b,
        color: glowColor,
        width: 1.0,
        sigma: 1.0,
        alpha: 0.22,
      );
    }

    // 侧区 / EMZ 面板里**不印任何文字**。
    //
    // 设计稿上那些「对方卡组 / DECK 0x01 / GRAVE 0x10 / EMZ-L / LOCK /
    // TAP N」是**设计说明**（位掩码、可变次数占位符），真实游戏垫不印这些；
    // 而且贴图贴在世界平面上，文字会被透视压掉约 45%，怎么补都发糊。
    // 卡组/墓地/除外这类信息由底部手牌栏与计数条以屏幕空间文字承担。

    return recorder.endRecording().toImageSync(width, height);
  }
}
