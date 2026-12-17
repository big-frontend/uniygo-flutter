import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:biz/components/card_image3d.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

import '../../models/field_layout.dart';
import '../../util/raycast_3d.dart';
import 'texture_plane_component.dart';
import 'card_badge.dart';

/// 单张场上卡的**纯 UI**：只回答「这张卡画成什么样」。
///
/// 六件事，全由外部状态驱动（卡片不做任何游戏逻辑判断）：
/// 1. 卡图渲染（表侧取卡号图片，未知/里侧取卡背）；
/// 2. [selectable] 为真时整张卡描一圈高亮边框；
/// 3. 里侧时展示卡背；
/// 4. [chainSequence] 非空时左上角显示 CL1 / CL2 …；
/// 5. [alert] 为真时右上角显示红色圆圈提醒；
/// 6. [count] 非空时右下角显示数量。
///
/// 三个角标都收敛为 [TexturePlaneComponent]：卡体只决定显隐和贴图来源，
/// 角标组件自己管 mesh/材质/异步加载/透明度/热重载。
///
/// **几何拾取在卡片内部**：卡知道自己的世界矩阵（位置/朝向/父级扇形
/// 变换）与尺寸，所以「射线有没有打在我身上」由 [rayDistance] 回答。
/// 命中后的业务分发由容器负责（手牌扇形 / 场地卡层各自知道自己要什么）。
///
/// 位置、朝向、入场/离场/受击动画一律不在这里——那些属于
/// ZoneGridComponent（场地逻辑），卡片只是它的一个可视子组件。
///
/// 场上卡和手牌共用这一个组件：场上卡用默认平铺姿态（卡面朝上），
/// 手牌传 [upright] 让它竖起来面向相机，尺寸由 [setSize] 按扇形排版给。
/// 两者的差别只有朝向和尺寸，没有任何渲染逻辑需要重写。
class CardComponent extends Component3D {
  CardComponent({
    required this._code,
    required this._faceDown,
    this._overlayCount = 0,
    this._upright = false,
  }) {
    _chainBadge = CardBadge(
      size: Vector2(CardBadge.chainW, CardBadge.chainH),
      position: Vector3(
        -Field3DLayout.cardW / 2 + CardBadge.chainW / 2 + 0.02,
        0.004,
        -Field3DLayout.cardH / 2 + CardBadge.chainH / 2 + 0.02,
      ),
    );
    // BAN 覆盖层：整卡大小压在卡面上方，显示「发动无效 / 效果无效」。
    _banBadge = CardBadge(
      size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
      position: Vector3(0, 0.006, 0),
    );
    _alertBadge = CardBadge(
      size: Vector2.all(CardBadge.alertSize),
      position: Vector3(
        Field3DLayout.cardW / 2 - CardBadge.alertSize / 2 - 0.02,
        0.004,
        -Field3DLayout.cardH / 2 + CardBadge.alertSize / 2 + 0.02,
      ),
    );
    _countBadge = CardBadge(
      size: Vector2(CardBadge.countW, CardBadge.countH),
      position: Vector3(
        Field3DLayout.cardW / 2 - CardBadge.countW / 2 - 0.02,
        0.004,
        Field3DLayout.cardH / 2 - CardBadge.countH / 2 - 0.02,
      ),
    );
    _counterBadge = CardBadge(
      size: Vector2(CardBadge.counterW, CardBadge.counterH),
      position: Vector3(
        -Field3DLayout.cardW / 2 + CardBadge.counterW / 2 + 0.02,
        0.004,
        Field3DLayout.cardH / 2 - CardBadge.counterH / 2 - 0.02,
      ),
    );
    _faceImage = CardImage3D(
      code: _code,
      faceDown: _faceDown,
      width: Field3DLayout.cardW,
      height: Field3DLayout.cardH,
    );
    // 竖立：绕 **X** 轴 +90°，让卡面法线从 +Y 转到 +Z。
    // euler 的参数顺序是 (yaw=Y, pitch=X, roll=Z)，所以写第 2 个参数；
    // 写成 euler(pi/2, 0, 0) 是绕 Y 转（原地打了个转，卡面仍然平躺）。
    //
    // 在构造期就设好而不是等 onLoad：拾取要读 [_body] 的世界矩阵，
    // 尚未上屏的卡（单测、预热）也必须算得对。
    if (_upright) {
      _body.rotation.setFrom(Quaternion.euler(0, math.pi / 2, 0));
    }
  }

  /// 是否竖立（手牌扇形用）：平铺卡是 XZ 平面、法线 +Y；竖立时整块卡体绕
  /// X 轴 +90°，变成面向 +Z 的 XY 四边形。纯朝向，不含任何场地语义。
  final bool _upright;

  /// 整体不透明度（手牌淡入用）。
  double _opacity = 1;

  /// 当前卡面世界尺寸（默认设计稿卡尺寸）。
  double _width = Field3DLayout.cardW;
  double _height = Field3DLayout.cardH;

  /// 所有网格挂在这层上，好统一做竖立旋转。
  final _BodyGroup _body = _BodyGroup();

  int _code;
  bool _faceDown;
  int _overlayCount;

  /// 翻面 tween：卡背 → 卡面（280ms，绕竖轴压扁到边后换面再展开）。
  ///
  /// 只在[playFlip]时启动；update 里推进。用 Z 轴压扁而不是真绕轴旋转：
  /// 卡面是单面 PlaneMesh，转过去会露出背面（不可见/镜像）。
  static const Duration _flipDuration = Duration(milliseconds: 280);
  double _flipElapsed = 0;
  bool _flipActive = false;
  bool _flipSwapped = false;

  /// 正在翻面（状态同步要避让，别在中途把卡面直接改掉）。
  bool get isFlipping => _flipActive;

  bool _selectable = false;

  /// 悬停态用可空存储：热重载新增字段时，老实例上这个字段会是 null，
  /// 非空 bool 会在下一次读它时直接抛 TypeError（卡面渲染中断）。
  bool? _hoveredState;
  int? _chainSequence;

  /// 连锁失败类型（发动被无效 / 效果被无效）；null = 正常。
  ChainFailure? _chainFailure;
  bool _alert = false;

  ChainFailure? get chainFailure => _chainFailure;

  /// 卡面图片组件（表侧卡图 / 里侧卡背的纹理加载与材质）。
  late final CardImage3D _faceImage;

  /// 边框材质：常态近黑（读作卡的厚度），可选中时换成高亮青。
  ///
  /// 用 **UnlitMaterial 而不是 SpatialMaterial**：边框只是「卡有多厚」的
  /// 一层面，不需要受光；受光材质会进光照 UBO，场上 + 手牌几十张卡同时
  /// 用它时实机会出现花屏/横条，而且被两盏点光照成浅灰（和设计稿的深色
  /// 边不符）。无光照之后这两个问题一起消失，还省一批 uniform 上传。
  final UnlitMaterial _frameMaterial = UnlitMaterial(albedoColor: _frameIdle);

  /// 四枚角标各自是独立的 [CardBadge] Component3D。
  late final CardBadge _chainBadge;
  late final CardBadge _banBadge;
  late final CardBadge _alertBadge;
  late final CardBadge _countBadge;
  late final CardBadge _counterBadge;

  final List<MeshComponent> _overlaySlabs = [];
  final List<UnlitMaterial> _overlayMaterials = [];

  /// 右下角数量（超量素材数）；null = 不显示。牌堆张数由 PileComponent 自己画。
  int? _count;

  /// 当前卡上的指示物（counterType -> count）；空 = 不显示徽章。
  Map<int, int> _counters = const {};

  /// 超量素材薄片材质（卡背贴图）。
  ///
  /// 颜色刻意调成**亮青**：素材薄片本身是卡背（深蓝），压在深色场地上
  /// 完全看不出来；乘一层青色后既保留卡背纹理，又能在暗底上读出边缘。
  final UnlitMaterial _overlayMaterial = UnlitMaterial(
    albedoColor: const ui.Color(0xFFA8ECFF),
  );
  bool _hasOverlayTexture = false;

  static const ui.Color _frameIdle = ui.Color(0xFF161B28);
  static const ui.Color _frameSelectable = ui.Color(0xFF22E6FF);

  /// 鼠标悬停：比常态亮、但不抢「可选中」的青色。
  static const ui.Color _frameHover = ui.Color(0xFF3E6F8C);

  int get code => _code;
  bool get faceDown => _faceDown;

  // ───────────────────────── 外部设置的状态 ─────────────────────────
  /// 设置卡面的**世界尺寸**（默认 [Field3DLayout.cardW] × [Field3DLayout.cardH]）。
  ///
  /// 手牌扇形每张卡的宽高随排版变化，用这里改而不是改组件 scale——卡体的
  /// 边框/角标/素材都挂在 [_body] 下，跟着一起按比例缩放，语义更直观。
  void setSize(double width, double height) {
    if (width <= 0 || height <= 0) return;
    if ((width - _width).abs() < 1e-4 && (height - _height).abs() < 1e-4) {
      return;
    }
    _width = width;
    _height = height;
    // 尺寸只是 [_body] 的缩放，不依赖网格是否已建好；上屏前也能算对。
    _applySize();
  }

  double get width => _width;
  double get height => _height;

  void _applySize() {
    _body.scale = Vector3(
      _width / Field3DLayout.cardW,
      1,
      _height / Field3DLayout.cardH,
    );
  }

  /// 整体不透明度（手牌淡入用；同时作用于卡图/边框/角标/素材）。
  set opacity(double value) {
    final v = value.clamp(0.0, 1.0);
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
    _applyOpacity();
  }

  double get opacity => _opacity;

  void _applyOpacity() {
    _faceImage.opacity = _opacity;
    _applyFrameColor();
    _chainBadge.opacity = _opacity;
    _banBadge.opacity = _opacity;
    _alertBadge.opacity = _opacity;
    _countBadge.opacity = _opacity;
    _counterBadge.opacity = _opacity;
    for (final material in _overlayMaterials) {
      material.albedoColor = const ui.Color(
        0xFFB7C6DA,
      ).withValues(alpha: _opacity);
    }
  }

  /// 卡号 + 是否里侧；变化才重取纹理。
  void setFace({required int code, required bool faceDown}) {
    if (code == _code && faceDown == _faceDown) return;
    _code = code;
    _faceDown = faceDown;
    _faceImage.setFace(code: code, faceDown: faceDown);
  }

  /// 从卡背翻到卡面：起步先显卡背，中途（t=0.5）换面，再展开。
  ///
  /// 用于「卡组顶被公开」这类一次性披露；重复调用会从头重放。
  void playFlip() {
    // 不判 isLoaded：刚创建（尚未 onLoad）的顶卡也要能排上翻面，
    // tween 只在 update 里推进，scale/material 在挂载前设置是安全的。
    _flipActive = true;
    _flipElapsed = 0;
    _flipSwapped = false;
    // 起步必须是卡背，才有「翻出来」的观感（顶卡此前通常已是卡面）。
    if (!_faceDown) {
      _faceDown = true;
      _faceImage.setFace(code: _code, faceDown: true);
    }
    _body.scale.setFrom(Vector3(1, 1, 1));
  }

  /// 整卡边框高亮（选择窗口里「这张可点」）。
  set selectable(bool value) {
    if (value == _selectable) return;
    _selectable = value;
    _applyFrameColor();
  }

  /// 鼠标悬停态：边框提亮一档（3D 场地是透视投影、卡又小，没有 hover 反馈
  /// 时点击像碰运气；可选中态优先级更高，不被 hover 覆盖）。
  bool get hovered => _hoveredState ?? false;

  set hovered(bool value) {
    if (value == hovered) return;
    _hoveredState = value;
    _applyFrameColor();
  }

  void _applyFrameColor() {
    // 被无效的卡：边框直接亮危险色（红=发动无效 / 琥珀=效果无效），
    // 优先于选中/悬停色，一眼能从整排卡里挑出失败的那张。
    final failure = _chainFailure;
    final color = failure == ChainFailure.negated
        ? const ui.Color(0xFFFF3B5C)
        : failure == ChainFailure.disabled
        ? const ui.Color(0xFFFFB84D)
        : _selectable
        ? _frameSelectable
        : hovered
        ? _frameHover
        : _frameIdle;
    _frameMaterial.albedoColor = color.withValues(alpha: _opacity);
  }

  bool get selectable => _selectable;

  /// 右下角数量（牌堆剩余 / 素材数）；null = 隐藏。
  ///
  /// 数字直接烘成贴图（[CardBadge.count]），按数值缓存，换数字才重烘。
  set count(int? value) {
    final v = value == null || value < 0 ? null : value;
    if (v == _count) return;
    _count = v;
    if (v == null) {
      _countBadge.hide();
    } else {
      _countBadge.show(() => CardBadge.count(v));
    }
  }

  int? get count => _count;

  /// 左上角连锁序列（null 隐藏）；negated 时画红框 + 斜杠。
  set chainSequence(int? value) {
    if (value == _chainSequence) return;
    _chainSequence = value;
    _applyChainBadge();
  }

  /// 失败类型变化：更新 BAN 覆盖层 + 边框配色。
  set chainFailure(ChainFailure? value) {
    if (value == _chainFailure) return;
    _chainFailure = value;
    _applyChainBadge();
  }

  /// 兼容旧调用：true = 发动被无效；false = 清除。
  set chainNegated(bool value) {
    if (value == (_chainFailure != null)) return;
    _chainFailure = value ? ChainFailure.negated : null;
    _applyChainBadge();
  }

  void _applyChainBadge() {
    final failure = _chainFailure;
    final sequence = _chainSequence;
    if (sequence == null) {
      _chainBadge.hide();
    } else {
      _chainBadge.show(
        () => CardBadge.chain(sequence, negated: failure != null),
      );
    }
    if (failure == null) {
      _banBadge.hide();
    } else {
      _banBadge.show(() => CardBadge.ban(failure));
    }
    _applyFrameColor();
  }

  /// 指示物总数（counterType 明细由检视面板展示；卡面只显示总量）。
  set counters(Map<int, int> value) {
    if (_sameCounterMap(_counters, value)) return;
    _counters = Map.unmodifiable(value);
    final total = _counters.values.fold<int>(0, (sum, n) => sum + n);
    if (total <= 0) {
      _counterBadge.hide();
    } else {
      _counterBadge.show(() => CardBadge.counter(total));
    }
  }

  Map<int, int> get counters => _counters;

  static bool _sameCounterMap(Map<int, int> a, Map<int, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  /// 右上角红色圆圈提醒是否点亮。
  bool get alert => _alert;

  /// 右上角红色圆圈提醒。
  set alert(bool value) {
    if (value == _alert) return;
    _alert = value;
    if (value) {
      _alertBadge.show(CardBadge.alert);
    } else {
      _alertBadge.hide();
    }
  }

  /// XYZ 素材数（垫在卡下方的薄片）。
  int get overlayCount => _overlayCount;

  set overlayCount(int value) {
    if (value == _overlayCount) return;
    _overlayCount = value;
    if (isLoaded) _syncOverlays();
  }

  // ───────────────────────── 构建 ─────────────────────────

  @override
  Future<void> onLoad() async {
    await _body.addAll([
      // 边框：比卡面略大的平铺薄板，垫在卡面下方（厚度在 Y 轴）。
      MeshComponent(
        mesh: CuboidMesh(
          size: Vector3(
            Field3DLayout.cardW + 0.05,
            Field3DLayout.cardThickness,
            Field3DLayout.cardH + 0.05,
          ),
          material: _frameMaterial,
        ),
        position: Vector3(0, -0.008, 0),
      ),
      // 卡面：PlaneMesh 本就躺在 XZ 平面、法线 +Y。
      _faceImage,
      _chainBadge,
      _banBadge,
      _alertBadge,
      _countBadge,
      _counterBadge,
    ]);
    await add(_body);
    if (_counters.isEmpty) _counterBadge.hide();
    _applySize();
    _syncOverlays();
  }

  /// 超量素材薄片用卡背纹理（懒加载一次）。
  void _loadOverlayFace() {
    if (_hasOverlayTexture) return;
    // 不判 isLoaded：cardBack() 命中缓存时是同步回调，而本方法在 onLoad
    // 里就会调，判了会让素材薄片永远停在占位色。
    CardTextureCache.instance.cardBack().then((texture) {
      _hasOverlayTexture = true;
      _overlayMaterial.albedoTexture = texture;
    });
  }

  void _syncOverlays() {
    // XYZ 素材：真卡是**垫在超量怪兽底下**的一摞卡，俯视机位只看得到从
    // 卡沿探出来的一条边。这里就用卡背薄片（比卡略小、逐张向外错开）来
    // 表达——既有「一摞卡」的观感，也不依赖额外烘焙的资源。
    _loadOverlayFace();
    while (_overlaySlabs.length < _overlayCount) {
      final i = _overlaySlabs.length;
      final side = i.isEven ? -1.0 : 1.0;
      final slab = MeshComponent(
        mesh: CuboidMesh(
          size: Vector3(
            // 比卡**略大**：素材压在卡下面，露出的是一圈边。
            Field3DLayout.cardW * 1.04,
            0.004,
            Field3DLayout.cardH * 1.04,
          ),
          material: _overlayMaterial,
        ),
        position: Vector3(
          // 左右交替偏一点，读起来是一小把被压住的卡。
          side * 0.02,
          // 必须低于卡面（y=0）：同一 XZ 上「更高 = 离相机更近」，排序才会
          // 让卡面盖住素材。
          -0.005 - 0.004 * i,
          // z 保持 0：一旦往相机方向（+Z）挪，距离反而变近，素材会翻到卡
          // 上面去（实机表现为卡面中间压了一块白板）。
          0,
        ),
        // 绕 Y 的轻微扇形（平铺卡在桌面内转）。
        rotation: Quaternion.euler(side * 0.04, 0, 0),
      );
      _overlaySlabs.add(slab);
      _overlayMaterials.add(_overlayMaterial);
      add(slab);
    }
    while (_overlaySlabs.length > _overlayCount) {
      _overlaySlabs.removeLast().removeFromParent();
      if (_overlayMaterials.isNotEmpty) _overlayMaterials.removeLast();
    }
  }

  // ───────────────────────── 交互 ─────────────────────────

  /// 射线命中本卡时返回世界距离，未命中返回 null。
  ///
  /// 判定在卡体自己的平面里做（见 [intersectLocalRect]）：竖立卡已经由
  /// [_body] 转过 90°，平铺卡本来就躺在 XZ 平面，两种朝向共用一套几何，
  /// 也不受父级（手牌扇形）旋转/缩放影响。
  double? rayDistance(Ray3D ray) {
    // 卡的局部空间是「网格原始尺寸」，实际宽高烘在 [_body] 的缩放里；
    // 两者乘起来才是卡体的世界变换（含父级扇形/场地的旋转与位置）。
    final localToWorld = worldTransformMatrix.clone()
      ..multiply(_body.transformMatrix);
    return intersectLocalRect(
      ray: ray,
      localToWorld: localToWorld,
      width: Field3DLayout.cardW,
      height: Field3DLayout.cardH,
    );
  }

  bool hitTest(Ray3D ray) => rayDistance(ray) != null;

  void _advanceFlip(double dt) {
    if (!_flipActive) return;
    _flipElapsed += dt;
    final total = _flipDuration.inMilliseconds / 1000.0;
    final t = (_flipElapsed / total).clamp(0.0, 1.0);
    // 余弦压扁：t=0 展开 → t=0.5 贴边 → t=1 展开；留 0.02 避免零缩放。
    final squeeze = math.cos(t * math.pi).abs().clamp(0.02, 1.0);
    _body.scale.setFrom(Vector3(1, 1, squeeze));
    if (!_flipSwapped && t >= 0.5) {
      _flipSwapped = true;
      // 贴边瞬间换面：前半段是卡背，后半段是卡面。
      _faceDown = false;
      _faceImage.setFace(code: _code, faceDown: false);
    }
    if (t >= 1) {
      _flipActive = false;
      _body.scale.setFrom(Vector3(1, 1, 1));
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    _advanceFlip(dt);
    // 素材卡背纹理：万一首次异步加载没贴上，下一帧继续补。
    if (!_hasOverlayTexture && _overlayCount > 0) {
      _loadOverlayFace();
    }
  }

  @override
  void onHotReload() {
    super.onHotReload();
    if (!isLoaded) return;
    CardTextureCache.instance.invalidateBaked();
    CardBadge.invalidate();
    _faceImage.reload();
    _chainBadge.reload();
    _banBadge.reload();
    _alertBadge.reload();
    _countBadge.reload();
    _counterBadge.reload();
  }
}

/// 纯容器：承载卡体网格，竖立模式下整体绕 X 轴转 90°。
class _BodyGroup extends Component3D {}
