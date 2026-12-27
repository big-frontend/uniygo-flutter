import 'package:duel_room3/field/components/card/astral_sleeve.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';
import 'package:biz/components/card_image3d.dart';
import 'package:biz/duel/states/duel_chain_state.dart';

import '../../models/field_layout.dart';

import '../../util/raycast_3d.dart';
import '../../util/tween_3d.dart' show easeOutBack;
import 'card_back.dart';
import 'card_badge.dart';
import 'card_foreground.dart';

/// 单张场上卡的**纯 UI**：只回答「这张卡画成什么样」。
///
/// 卡图、卡背和描边随表示形式旋转。角标共享独立的正向坐标系，
/// 连锁、红点、素材数和指示物始终锚定在原来的角落。
/// 表侧怪兽显示右上角星级、阶级或连接值及底部攻守；里侧隐藏这些信息和刻度。
///
/// **几何拾取在卡片内部**：卡知道自己的世界矩阵（位置/朝向/父级扇形
/// 变换）与尺寸，所以「射线有没有打在我身上」由 [rayDistance] 回答。
/// 命中后的业务分发由容器负责（手牌扇形 / 场地卡层各自知道自己要什么）。
///
/// 区域级的位置/朝向/入场/离场/受击补间由 ZoneEffects 负责；卡面自身的
/// 翻转、连锁徽标弹入、前景发光等表现归本组件。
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
        CardBadge.statusY,
        -Field3DLayout.cardH / 2 + CardBadge.chainH / 2 + 0.02,
      ),
    );
    // 连锁失败遮罩位于常驻数值之上，连锁序号和提醒之下。
    _foreground = CardForeground(
      size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
      position: Vector3(0, 0.006, 0),
    );
    _alertBadge = CardBadge(
      size: Vector2.all(CardBadge.alertSize),
      position: Vector3(
        Field3DLayout.cardW / 2 - CardBadge.alertSize / 2,
        CardBadge.alertY,
        -Field3DLayout.cardH / 2 + CardBadge.alertSize / 2,
      ),
    );
    _kindBadge = CardBadge(
      size: Vector2(0.26, 0.12),
      position: Vector3(0.15, CardBadge.infoY, -Field3DLayout.cardH / 2 + 0.08),
    );
    _scaleBadge = CardBadge(
      size: Vector2(0.18, 0.11),
      position: Vector3(
        -0.19,
        CardBadge.infoY,
        -Field3DLayout.cardH / 2 + 0.245,
      ),
    );
    _statsBadge = CardBadge(
      size: Vector2(CardBadge.statsW, CardBadge.statsH),
      position: Vector3(
        0,
        CardBadge.infoY,
        Field3DLayout.cardH / 2 + CardBadge.statsH / 2 + 0.02,
      ),
    );
    _countBadge = CardBadge(
      size: Vector2(CardBadge.countW, CardBadge.countH),
      position: Vector3(
        Field3DLayout.cardW / 2 - CardBadge.countW / 2 - 0.02,
        CardBadge.statusY,
        Field3DLayout.cardH / 2 - CardBadge.countH / 2 - 0.02,
      ),
    );
    _counterBadge = CardBadge(
      size: Vector2(CardBadge.counterW, CardBadge.counterH),
      position: Vector3(
        -Field3DLayout.cardW / 2 + CardBadge.counterW / 2 + 0.02,
        CardBadge.statusY,
        Field3DLayout.cardH / 2 - CardBadge.counterH / 2 - 0.02,
      ),
    );
    _cardBack = CardBack(
      size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
      position: Vector3(0, 0, 0),
    );
    _faceImage = CardImage3D(
      width: Field3DLayout.cardW,
      height: Field3DLayout.cardH,
    );
    _applyFaceMode();
    // 竖立：绕 **X** 轴 +90°，让卡面法线从 +Y 转到 +Z。
    // euler 的参数顺序是 (yaw=Y, pitch=X, roll=Z)，所以写第 2 个参数；
    // 写成 euler(pi/2, 0, 0) 是绕 Y 转（原地打了个转，卡面仍然平躺）。
    //
    // 在构造期就设好而不是等 onLoad：拾取要读 [_body] 的世界矩阵，
    // 尚未上屏的卡（单测、预热）也必须算得对。
    if (_upright) {
      _body.rotation.setFrom(Quaternion.euler(0, math.pi / 2, 0));
      _badges.rotation.setFrom(_body.rotation);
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

  /// 手牌竖立、卡体缩放由这一层统一处理。
  final _BodyGroup _body = _BodyGroup();
  final _BodyGroup _badges = _BodyGroup();

  /// 仅抵消场地上的水平旋转，保留出入场缩放和手牌扇形的姿态。
  void alignBadgesToTable(double yaw) {
    _badges.rotation.setFrom(Quaternion.euler(-yaw, 0, 0));
  }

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
  bool _selected = false;

  /// 悬停态用可空存储：热重载新增字段时，老实例上这个字段会是 null，
  /// 非空 bool 会在下一次读它时直接抛 TypeError（卡面渲染中断）。
  bool? _hoveredState;
  int? _chainSequence;

  /// 连锁失败类型（发动被无效 / 效果被无效）；null = 正常。
  ChainFailure? _chainFailure;

  /// 本次离场是否由破坏导致；true 时前景改用裂纹破坏样式（无需先有失败）。
  bool _chainDestroyed = false;
  bool _alert = false;

  ChainFailure? get chainFailure => _chainFailure;
  bool get chainDestroyed => _chainDestroyed;

  set chainDestroyed(bool value) {
    if (value == _chainDestroyed) return;
    _chainDestroyed = value;
    _syncForeground();
  }

  /// 卡面图片组件（表侧卡图 / 里侧卡背的纹理加载与材质）。
  late final CardImage3D _faceImage;
  late final CardBack _cardBack;

  /// 边框材质：保持近黑实体厚度；高亮描边与发光由 [CardForeground] 负责。
  ///
  /// 用 **UnlitMaterial 而不是 SpatialMaterial**：边框只是「卡有多厚」的
  /// 一层面，不需要受光；受光材质会进光照 UBO，场上 + 手牌几十张卡同时
  /// 用它时实机会出现花屏/横条，而且被两盏点光照成浅灰（和设计稿的深色
  /// 边不符）。无光照之后这两个问题一起消失，还省一批 uniform 上传。
  final UnlitMaterial _frameMaterial = UnlitMaterial(albedoColor: _frameIdle);

  /// 各角标各自是独立的 [CardBadge] Component3D。
  late final CardBadge _chainBadge;
  late final CardBadge _alertBadge;
  late final CardBadge _countBadge;
  late final CardBadge _counterBadge;
  late final CardBadge _statsBadge;
  late final CardBadge _scaleBadge;
  late final CardBadge _kindBadge;

  /// 整卡前景图（位于角标之上）。
  late final CardForeground _foreground;

  final List<MeshComponent> _overlaySlabs = [];
  final List<UnlitMaterial> _overlayMaterials = [];

  /// 右下角数量（超量素材数）；null = 不显示。牌堆张数由 PileComponent 自己画。
  int? _count;
  String? _kind;
  String? _scales;
  String? _statsLabel;
  int? _level;
  int? _attack;
  int? _defense;

  bool _statsAreDefense = false;

  /// 当前卡上的指示物（counterType -> count）；空 = 不显示徽章。
  Map<int, int> _counters = const {};

  /// 外部指定的额外外发光色（null 时跟随卡面高亮色）。
  ui.Color? _glowColor;
  ui.Color? get glowColor => _glowColor;
  set glowColor(ui.Color? value) {
    if (value == _glowColor) return;
    _glowColor = value;
    _syncForeground();
  }

  /// 超量素材薄片材质（卡背贴图）。
  ///
  /// 颜色刻意调成**亮青**：素材薄片本身是卡背（深蓝），压在深色场地上
  /// 完全看不出来；乘一层青色后既保留卡背纹理，又能在暗底上读出边缘。
  final UnlitMaterial _overlayMaterial = UnlitMaterial(
    albedoColor: const ui.Color(0xFFA8ECFF),
  );
  bool _hasOverlayTexture = false;

  static const ui.Color _frameIdle = ui.Color(0xFF161B28);

  /// 与 r1 CardComponent/CardWidget 一致的亮青选中描边色。
  static const ui.Color _selectionCyan = ui.Color(0xFF00F0FF);

  /// 鼠标悬停：比常态亮、但不抢「可选中」的青色。
  static const ui.Color _frameHover = ui.Color(0xFF3E6F8C);

  int get code => _code;
  bool get faceDown => _faceDown;

  // ───────────────────────── 外部设置的状态 ─────────────────────────
  /// 设置卡面的**世界尺寸**（默认 [Field3DLayout.cardW] × [Field3DLayout.cardH]）。
  ///
  /// 手牌扇形每张卡的宽高随排版变化，用这里改而不是改组件 scale——卡体的
  /// 卡体和角标同步缩放，翻面压缩只影响卡体。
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
    _badges.scale.setFrom(_body.scale);
  }

  void setFlipScale(double squeeze) {
    _body.scale.z = _height / Field3DLayout.cardH * squeeze;
  }

  /// 整体不透明度（手牌淡入用；同时作用于卡图/边框/角标/素材）。
  set opacity(double value) {
    final v = value.clamp(0.0, 1.0);
    if ((v - _opacity).abs() < 0.001) return;
    _opacity = v;
    _applyOpacity();
  }

  double get opacity => _opacity;

  bool _dimmed = false;
  set dimmed(bool value) {
    if (_dimmed == value) return;
    _dimmed = value;
    _applyOpacity();
  }

  void _applyOpacity() {
    _faceImage.opacity = _opacity;
    _faceImage.material.albedoColor =
        (_dimmed ? const ui.Color(0xFF939BAB) : const ui.Color(0xFFFFFFFF))
            .withValues(alpha: _opacity);
    _cardBack.opacity = _opacity;
    _applyFrameColor();
    _chainBadge.opacity = _opacity;
    _foreground.opacity = _opacity;
    _alertBadge.opacity = _opacity;
    _countBadge.opacity = _opacity;
    _counterBadge.opacity = _opacity;
    _statsBadge.opacity = _opacity;
    _scaleBadge.opacity = _opacity;
    _kindBadge.opacity = _opacity;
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
    _applyFaceMode();
  }

  void _applyFaceMode() {
    final showBack = _faceDown || _code <= 0;
    _faceImage.visible = !showBack;
    _faceImage.setFace(code: showBack ? 0 : _code);
    if (showBack) {
      _cardBack.showCardBack();
    } else {
      _cardBack.hide();
    }
    _applyStats();
  }

  /// 攻守仅用于怪兽区，灵摆刻度也可出现在魔陷区。
  void setStats({
    required bool visible,
    required bool defense,
    int? level,
    int? rank,
    int? link,
    int? attack,
    int? defenseValue,
    int? baseAttack,
    int? baseDefense,
    int? lscale,
    int? rscale,
  }) {
    final before = (_kind, _scales, _statsLabel, _statsAreDefense);
    _kind = visible
        ? CardBadge.kindLabel(level: level, rank: rank, link: link)
        : null;
    _scales = CardBadge.scaleLabel(lscale, rscale);
    _statsLabel = visible
        ? CardBadge.statsLabel(
            attack: attack,
            defense: defenseValue,
            baseAttack: baseAttack,
            baseDefense: baseDefense,
          )
        : null;

    _statsAreDefense = defense;
    _level = level;
    _attack = attack;
    _defense = defenseValue;
    if (before != (_kind, _scales, _statsLabel, _statsAreDefense)) {
      _applyStats();
    }
  }

  /// 当前是否展示 ATK/DEF 角标（测试 / 调试用）。
  bool get dimmed => _dimmed;
  ({int? level, int? attack, int? defense}) get displayedStats =>
      (level: _level, attack: _attack, defense: _defense);
  String? get visibleStatsLabel => _faceDown || _code <= 0 ? null : _statsLabel;
  String? get visibleKind => _faceDown || _code <= 0 ? null : _kind;
  String? get visibleScales => _faceDown || _code <= 0 ? null : _scales;
  bool get statsVisible => visibleStatsLabel != null;

  /// 连锁徽标弹入时长（设计稿 F05：240ms 弹入，徽标随卡）。
  static const double chainPopSeconds = 0.24;
  static const double _chainPopFromScale = 0.01;
  double _chainPopElapsed = 0;
  bool _chainPopActive = false;

  /// 测试/调试：当前连锁角标缩放与显隐状态。
  double get chainBadgeScale => _chainBadge.scale.x;
  bool get chainBadgeVisible => _chainBadge.visible;

  void _applyStats() {
    final kind = visibleKind;
    if (kind == null) {
      _kindBadge.hide();
    } else {
      _kindBadge.show(() => CardBadge.kind(kind));
    }
    final scales = visibleScales;
    if (scales == null) {
      _scaleBadge.hide();
    } else {
      _scaleBadge.show(() => CardBadge.scales(scales));
    }
    final label = visibleStatsLabel;
    if (label == null) {
      _statsBadge.hide();
    } else {
      _statsBadge.show(() => CardBadge.statsTexture(label, _statsAreDefense));
    }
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
      _applyFaceMode();
    }
    setFlipScale(1);
  }

  /// 整卡边框高亮（选择窗口里「这张可点」）。
  set selectable(bool value) {
    if (value == _selectable) return;
    _selectable = value;
    _applyFrameColor();
    _syncForeground();
  }

  /// 已选中/已勾选态：比可选中更亮的整卡描边高亮。
  bool get selected => _selected;
  set selected(bool value) {
    if (value == _selected) return;
    _selected = value;
    _syncForeground();
  }

  /// 鼠标悬停态：边框提亮一档（3D 场地是透视投影、卡又小，没有 hover 反馈
  /// 时点击像碰运气；可选中态优先级更高，不被 hover 覆盖）。
  bool get hovered => _hoveredState ?? false;

  set hovered(bool value) {
    if (value == hovered) return;
    _hoveredState = value;
    _applyFrameColor();
    _syncForeground();
  }

  /// 卡面发光/整卡描边高亮颜色；空闲时为 null。
  ui.Color? get _highlightColor {
    if (_chainDestroyed) return const ui.Color(0xFFFF7A57);
    final failure = _chainFailure;
    if (failure != null) {
      return failure == ChainFailure.negated
          ? const ui.Color(0xFFFF3B5C)
          : const ui.Color(0xFFFFB84D);
    }
    if (_selected) return _selectionCyan;
    if (_selectable) return _selectionCyan;
    if (hovered) return _frameHover;
    return null;
  }

  void _applyFrameColor() {
    // 实体边框保持深色厚度；选中/悬停/失败的整卡描边高亮由前景层负责。
    _frameMaterial.albedoColor = _frameIdle.withValues(alpha: _opacity);
  }

  bool get selectable => _selectable;

  /// 右下角数量（牌堆剩余 / 素材数）；null = 隐藏。
  ///
  /// 数字直接烘成贴图（[CardBadge.count]），换数字才重烘。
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
  int? get chainSequence => _chainSequence;

  set chainSequence(int? value) {
    if (value == _chainSequence) return;
    _chainSequence = value;
    _applyChainBadge();
  }

  /// 失败类型变化：更新 BAN 前景图 + 边框配色。
  set chainFailure(ChainFailure? value) {
    if (value == _chainFailure) return;
    _chainFailure = value;
    if (value == null) _chainDestroyed = false;
    _applyChainBadge();
    _syncForeground();
  }

  /// 兼容旧调用：true = 发动被无效；false = 清除。
  set chainNegated(bool value) {
    if (value == (_chainFailure != null)) return;
    chainFailure = value ? ChainFailure.negated : null;
  }

  void _applyChainBadge() {
    final failure = _chainFailure;
    final sequence = _chainSequence;
    if (sequence == null) {
      _chainBadge.hide();
      _chainPopActive = false;
      _chainPopElapsed = 0;
    } else {
      _chainBadge.show(
        () => CardBadge.chain(sequence, negated: failure != null),
      );
      // 徽标弹入：0.01 → 1，easeOutBack，240ms；角标挂在卡体下，随卡移动。
      _chainPopElapsed = 0;
      _chainPopActive = true;
      _chainBadge.scale.setFrom(Vector3.all(_chainPopFromScale));
    }
    _applyFrameColor();
  }

  void _advanceChainPop(double dt) {
    if (!_chainPopActive) return;
    _chainPopElapsed += dt;
    final t = (_chainPopElapsed / chainPopSeconds).clamp(0.0, 1.0);
    final scale =
        _chainPopFromScale + (1 - _chainPopFromScale) * easeOutBack(t);
    _chainBadge.scale.setFrom(Vector3.all(scale));
    if (t >= 1) {
      _chainPopActive = false;
      _chainBadge.scale.setFrom(Vector3.all(1));
    }
  }

  void _syncForeground() {
    final highlight = _highlightColor;
    _foreground.setChainFailure(_chainFailure, destroyed: _chainDestroyed);
    _foreground.setHighlight(highlight);
    // 与 r1 对齐：可选中只描边；已选中才带亮青外发光，显式 glowColor 可覆盖。
    _foreground.setGlow(
      _glowColor ?? ((_selected || _selectable) ? highlight : null),
    );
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
      // 卡背 / 卡面互斥显示，表侧由 CardImage3D 异步加载卡面。
      _cardBack,
      _faceImage,
      _foreground,
    ]);
    // 与 CardBadge 的层高一致，透明贴图从底到顶绘制。
    await _badges.addAll([
      _statsBadge,
      _scaleBadge,
      _kindBadge,
      _countBadge,
      _counterBadge,
      _chainBadge,
      _alertBadge,
    ]);
    await addAll([_body, _badges]);
    if (_counters.isEmpty) _counterBadge.hide();
    _applySize();
    _syncOverlays();
  }

  /// 超量素材薄片用卡背纹理（懒加载一次）。
  void _loadOverlayFace() {
    if (_hasOverlayTexture) return;
    // 不判 isLoaded：cardBack() 命中缓存时是同步回调，而本方法在 onLoad
    // 里就会调，判了会让素材薄片永远停在占位色。
    AstralSleeve.texture().then((texture) {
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
    setFlipScale(squeeze);
    if (!_flipSwapped && t >= 0.5) {
      _flipSwapped = true;
      // 贴边瞬间换面：前半段是卡背，后半段是卡面。
      _faceDown = false;
      _applyFaceMode();
    }
    if (t >= 1) {
      _flipActive = false;
      setFlipScale(1);
    }
  }

  @override
  void update(double dt) {
    if (_dimmed) {
      _faceImage.material.albedoColor = const ui.Color(
        0xFF939BAB,
      ).withValues(alpha: _opacity);
    }
    super.update(dt);
    _advanceFlip(dt);
    _advanceChainPop(dt);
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
    _faceImage.reload();
    _cardBack.reload();
    _chainBadge.reload();
    _foreground.reload();
    _alertBadge.reload();
    _countBadge.reload();
    _counterBadge.reload();
    _statsBadge.reload();
    _scaleBadge.reload();
    _kindBadge.reload();
  }
}

/// 纯容器：承载卡体网格，竖立模式下整体绕 X 轴转 90°。
class _BodyGroup extends Component3D {}
