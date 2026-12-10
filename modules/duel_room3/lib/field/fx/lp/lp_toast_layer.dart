import 'dart:async';
import 'dart:ui' as ui;

import 'package:duel_room3/field/fx/lp/plate_key.dart';
import 'package:flame_3d/camera.dart';
import 'package:biz/duel/states/duel_status_state.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../../theme/cyber_palette.dart';
import '../../util/tween_3d.dart';
import 'lp_plate.dart';
import 'lp_toast_feed.dart';

/// 内部 LP 飘字层：伤害/回复/支付/直接变值时，在受影响玩家一侧弹出
/// 一张永远面向相机的数字牌（大字号 +/- 数字 + 中文类型标签）。
///
/// 表现层拆成两半，各管一件事：
/// - [LpToastFeed] 管「哪一侧该显示什么数字」——同侧同类型 800ms 内合并
///   累加、计时重置，规则可以脱离 GPU 单测（与 room1 的 2D toast 同源）；
/// - 本组件管「怎么显示」——程序化烘焙贴图 + 弹入/停留/上飘淡出。
///
/// 为什么数字和标签烘在同一张贴图里：flame_3d 没有文本组件，一张
/// [PlaneMesh] + 一个 [UnlitMaterial] 就是全部预算。拆成「数字字形 +
/// 标签字形」要多十几个网格和材质；而中文标签本来就得整段 Paragraph
/// 排版，干脆把底板、数字、标签一次画完。
///
/// 动画（与 room1 的 `LpChangeToastComponent` 逐段一致，总 1.4s）：
/// 0 → 150ms 缩放弹入（easeOutBack）→ 停留 → 末 350ms 上飘淡出。
/// 补间走 [TweenEngine3D]：同一个引擎同时驱动两块牌面；因为引擎只能
/// 整体 clear、不能单条取消，这里用「每侧动画令牌」让被顶掉的旧补间
/// 立即失效（各组件自己的动画令牌）。
///
/// 生命周期：组件常驻，[show] 可重复调用；条目在 [LpToastFeed.lifetime]
/// 到期后由 feed 丢弃，牌面在同一帧收成不可见。
class LpToastLayer extends Component3D {
  /// [selfAnchor] / [oppAnchor] 是两块牌面的**世界坐标**（通常放在玩家
  /// 名牌上方一点）；[selfPlayer] 是坐在 [selfAnchor] 一侧的引擎玩家编号。
  ///
  /// 为什么要显式给 selfPlayer：`DuelBoardState.myController` 不一定是 0
  ///（换边/观战时由房间决定），而构造签名里的两个锚点只区分「我方/对方」。
  /// 默认 0 覆盖绝大多数的自机在下半场的情况；换边时调用方传真实编号即可。
  LpToastLayer({
    required this.camera,
    required this.selfAnchor,
    required this.oppAnchor,
    this.selfPlayer = 0,
  });

  final CameraComponent3D camera;

  /// 我方牌面锚点（世界坐标）。
  final Vector3 selfAnchor;

  /// 对方牌面锚点（世界坐标）。
  final Vector3 oppAnchor;

  /// 坐在 [selfAnchor] 一侧的引擎玩家编号（默认 0）。
  final int selfPlayer;

  /// 牌面世界尺寸。10:3 与烘焙画布 640×192 同比，字形不会被拉伸。
  static const double plateWidth = 1.2;
  static const double plateHeight = 0.36;

  /// 总时长：与 [LpToastFeed.lifetime] 同源。
  ///
  /// 两个时钟必须同源，否则会出现「feed 已经丢掉条目、牌面还挂在场上」
  /// 或「牌面提前淡完、条目还活着」的两头不靠。
  static const double totalDuration = LpToastFeed.lifetimeSeconds;

  /// 弹入时长（room1 的 150ms）。
  static const double scaleInDuration = 0.15;

  /// 末段上飘淡出时长（room1 的 350ms）。
  static const double fadeOutDuration = 0.35;

  /// 淡出期间上飘的世界距离（约牌面高度的 45%，读起来是"往上飘走"）。
  static const double riseHeight = 0.16;

  /// 缩放到 0 会退化矩阵；留一个极小值，视觉上等同不可见。
  static const double _minScale = 0.01;

  /// 烘焙画布尺寸（2 倍于最坏情况下的屏幕尺寸，保证字形清晰）。
  static const double _bakeW = 640;
  static const double _bakeH = 192;

  final LpToastFeed _feed = LpToastFeed();
  final TweenEngine3D _tweens = TweenEngine3D();

  /// player → 牌面（根节点固定原点，所以子节点的 position 就是世界坐标）。
  final Map<int, LpPlate> _plates = {};

  /// player → 当前动画令牌（新事件顶掉旧补间用）。
  final Map<int, int> _animTokens = {};

  /// 已烘焙贴图（键相同直接复用，绝不每帧重建）。
  ///
  /// 不设上限：一局里出现过的 LP 变动数值是有限的小集合（通常十几个），
  /// 640×192 的 RGBA 贴图总量可以接受；真要做上限，也该和 `CardTextureCache`
  /// 一样走 LRU，而不是每帧重建。
  final Map<PlateKey, ImageTexture> _textures = {};

  /// 烘焙中的键 → 等待挂图的回调（同一数字在两侧同时弹出时只烘一次）。
  final Map<PlateKey, List<void Function(ImageTexture)>> _pending = {};

  bool _built = false;

  /// 摄入一条 LP 变动事件。
  ///
  /// 可重复调用：同侧同类型 800ms 内的连续事件由 feed 合并成一个累加值，
  /// 动画重新从弹入开始（对应 room1 的"计时重置"）。
  void show(LpChangeEvent event) {
    final entry = _feed.push(event);
    if (entry == null) return;
    // onLoad 还没建牌面：feed 已经记下，装配时补播，避免第一批事件
    // 在场景就绪前丢掉。
    if (!_built) return;
    _startAnimation(entry);
  }

  @override
  Future<void> onLoad() async {
    _build();
    // 装配前到达的事件：feed 已经合并好，这里按"刚弹出"补播。
    for (final entry in _feed.entries) {
      _startAnimation(entry);
    }
  }

  /// 建两块牌面（每侧一个，之后只换贴图，不再增删组件）。
  ///
  /// 根节点必须留在原点、保持单位朝向：两个子节点各自带**世界锚点**，
  /// 如果根跟着 billboard 旋转，子节点的锚点会绕原点一起转，牌面就跑到
  /// 场地外面去了。朝向由每块牌面各自在 update 里算。
  void _build() {
    for (var player = 0; player < 2; player++) {
      // 初始全透明：贴图还没烘好时不能先闪一帧白块。
      final material = UnlitMaterial(albedoColor: const ui.Color(0x00FFFFFF));
      final mesh = MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(plateWidth, plateHeight),
          material: material,
        ),
        position: _anchorFor(player),
        scale: Vector3.all(_minScale),
      );
      add(mesh);
      _plates[player] = LpPlate(
        player: player,
        mesh: mesh,
        material: material,
      );
    }
    _built = true;
  }

  /// 玩家编号 → 牌面锚点。
  Vector3 _anchorFor(int player) =>
      player == selfPlayer ? selfAnchor : oppAnchor;

  /// 该侧弹入 + 停留 + 上飘淡出。
  void _startAnimation(LpToastEntry entry) {
    final plate = _plates[entry.player];
    if (plate == null) return;
    final token = (_animTokens[entry.player] ?? 0) + 1;
    _animTokens[entry.player] = token;
    _ensureTexture(plate, _keyFor(entry));
    // 先摆正再弹入：否则第一帧会看到牌面平躺在场地上。
    _faceCamera(plate);
    // 先把牌面压到最小：合并时旧数字的残留不会闪一帧。
    _applyVisual(plate, 0);
    _tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: totalDuration,
        // 进度线性推进：缩放/淡出在 _applyVisual 里各取一段，缓动分段做。
        ease: easeLinear,
        apply: (t) {
          // 被同侧更新的事件顶掉：旧补间立即失效（引擎不能单条取消）。
          if (_animTokens[entry.player] != token) return;
          _applyVisual(plate, t);
        },
        onComplete: () {
          if (_animTokens[entry.player] != token) return;
          _hide(plate);
        },
      ),
    );
  }

  /// t ∈ [0,1] 映射到缩放、上飘、透明度。
  void _applyVisual(LpPlate plate, double t) {
    final elapsed = t * totalDuration;
    // 弹入：0 → 150ms，easeOutBack 允许轻微过冲。
    final pop = (elapsed / scaleInDuration).clamp(0.0, 1.0);
    final scale = _minScale + (1 - _minScale) * easeOutBack(pop);
    // 淡出：只占末 350ms，之前整段保持不透明。
    final fade =
        ((elapsed - (totalDuration - fadeOutDuration)) / fadeOutDuration).clamp(
          0.0,
          1.0,
        );
    final anchor = _anchorFor(plate.player);
    plate.visible = true;
    plate.mesh.scale.setFrom(Vector3.all(scale));
    plate.mesh.position.setFrom(
      Vector3(anchor.x, anchor.y + fade * riseHeight, anchor.z),
    );
    // 贴图没就绪时保持全透明（材质默认纹理是白块）；就绪后按动画淡出。
    final alpha = plate.textureReady ? 1 - fade : 0.0;
    plate.material.albedoColor = const ui.Color(
      0xFFFFFFFF,
    ).withValues(alpha: alpha.clamp(0.0, 1.0));
  }

  /// 收起牌面（条目到期 / 动画结束）。
  void _hide(LpPlate plate) {
    if (!plate.visible) return;
    plate.visible = false;
    plate.mesh.scale.setFrom(Vector3.all(_minScale));
    plate.material.albedoColor = const ui.Color(0x00FFFFFF);
  }

  /// billboard：让平面正对相机，同时保证文字上边朝屏幕上方。
  ///
  /// 不要用 yaw/pitch 的欧拉角硬拼：相机带俯角时，平面的局部上方向会被
  /// 卷进去，文字会沿场地投影成斜条。这里直接按相机基向量建旋转矩阵：
  /// - 局部 +X → 相机 right
  /// - 局部 +Y（平面法线）→ 指向相机
  /// - 局部 +Z → 相机 down（因此贴图上方 -Z → 屏幕上）
  void _faceCamera(LpPlate plate) {
    // 用**相机基**而不是「牌面到相机的连线」做 billboard。
    //
    // 后者对偏轴的牌面会让 right/down 带上水平分量，俯视时文字会被卷成
    // 斜条；这里直接取相机 forward/right/screen-up，所有牌面严格与屏幕
    // 平行，长边必然水平。
    final forward = camera.forward;
    if (forward.length2 < 1e-8) return;
    forward.normalize();
    final right = camera.right;
    if (right.length2 < 1e-8) return;
    right.normalize();
    final screenUp = right.cross(forward)..normalize();
    final normal = -forward; // 相机反方向 = 平面法线，正对镜头
    final down = -screenUp;

    // flame_3d 的 Matrix3/Quaternion 按列读取基向量：
    // 第 0 列 right、第 1 列 normal、第 2 列 down。
    final rotation = Matrix3.identity()
      ..setEntry(0, 0, right.x)
      ..setEntry(1, 0, right.y)
      ..setEntry(2, 0, right.z)
      ..setEntry(0, 1, normal.x)
      ..setEntry(1, 1, normal.y)
      ..setEntry(2, 1, normal.z)
      ..setEntry(0, 2, down.x)
      ..setEntry(1, 2, down.y)
      ..setEntry(2, 2, down.z);
    plate.mesh.rotation.setFrom(Quaternion.fromRotation(rotation));
  }

  @override
  void update(double dt) {
    // feed 先推进：条目到期后本帧就要把牌面收掉，避免多留一帧透明牌。
    final entries = _feed.tick(dt);
    _tweens.tick(dt);
    if (!_built) return;
    for (final plate in _plates.values) {
      if (entries.any((entry) => entry.player == plate.player)) {
        _faceCamera(plate);
      } else {
        _hide(plate);
      }
    }
  }

  @override
  void onRemove() {
    _tweens.clear();
    _feed.clear();
    super.onRemove();
  }

  // ───────────────────────── 贴图烘焙 ─────────────────────────

  PlateKey _keyFor(LpToastEntry entry) => (
    amount: entry.delta.abs(),
    kind: entry.kind,
    // delta==0 时符号位没有意义（_signedText 会直接画 "0"）。
    heal: entry.delta > 0,
  );

  /// 确保牌面挂上目标键的贴图（命中缓存同步挂，否则异步烘一次）。
  void _ensureTexture(LpPlate plate, PlateKey key) {
    if (plate.key == key && plate.textureReady) return;
    plate.key = key;
    plate.textureReady = false;

    final cached = _textures[key];
    if (cached != null) {
      plate.material.albedoTexture = cached;
      plate.textureReady = true;
      return;
    }

    void attach(ImageTexture texture) => _attach(plate, key, texture);

    final waiters = _pending[key];
    if (waiters != null) {
      // 同一张图正在烘：排队，烘好后一起挂（两侧同时弹出时只烘一次）。
      waiters.add(attach);
      return;
    }
    _pending[key] = [attach];
    unawaited(_bake(key));
  }

  /// 烘一张贴图：深色圆角底板 + 类型色描边 + 大字号数字 + 中文标签。
  Future<void> _bake(PlateKey key) async {
    try {
      final image = await _bakePlate(key);
      final texture = await ImageTexture.create(image);
      // ImageTexture.create 已经把像素拷进 ByteData（见 flame_3d 源码），
      // ui.Image 本身不再被引用：及时释放 native 内存，否则一局下来会攒下
      // 几十张 640×192 的位图，等 GC 回收太晚。
      image.dispose();
      _textures[key] = texture;
      final waiters =
          _pending.remove(key) ?? const <void Function(ImageTexture)>[];
      for (final waiter in waiters) {
        waiter(texture);
      }
    } catch (_) {
      // 烘焙失败（如 GPU 上下文已销毁）：清掉等待队列，下一次事件重试。
      // 这里不 rethrow：演出层的问题不该把整场对局带崩。
      _pending.remove(key);
    }
  }

  void _attach(LpPlate plate, PlateKey key, ImageTexture texture) {
    // 不检查 isMounted：烘焙回调可能在组件摘除之后才回来，而牌面 / 材质
    // 都是普通 Dart 对象（没有 GPU 资源可泄漏），写进已摘除的引用上无害；
    // 反过来加一道"必须已挂载"的闸，会让装配前/摘除后的烘焙全部作废。
    // 等待期间可能又来了新数值：只有牌面仍需要这张图时才挂。
    if (plate.key != key) return;
    plate.material.albedoTexture = texture;
    plate.textureReady = true;
  }

  /// 画布排版：底板 / 数字 / 标签。
  ///
  /// 为什么用 ParagraphBuilder 而不是逐个画字形：中文标签没有现成的
  /// 字形图集，而 `DigitAtlas` 只有 0-9 与 CL 前缀；整段排版同时解决
  /// 中英文混排、居中和字距，一次 drawParagraph 就够。
  Future<ui.Image> _bakePlate(PlateKey key) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final accent = _accentFor(key.kind);

    final rect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, _bakeW, _bakeH),
      const ui.Radius.circular(26),
    );
    // 底板：近黑深蓝（与 HUD 面板同色）+ 类型色描边。圆角外保持透明，
    // 这样淡出时牌面边缘不会糊成一个方块。
    canvas.drawRRect(rect, ui.Paint()..color = const ui.Color(0xE60A1220));
    canvas.drawRRect(
      rect,
      ui.Paint()
        ..color = accent.withValues(alpha: 0.85)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    final number = _paragraph(
      _signedText(key),
      color: accent,
      fontSize: 104,
      fontWeight: ui.FontWeight.w900,
      shadows: const [ui.Shadow(color: ui.Color(0xFF000000), blurRadius: 6)],
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(number, const ui.Offset(0, 4));

    final label = _paragraph(
      _labelFor(key.kind),
      color: const ui.Color(0xD9EAF6FF),
      fontSize: 34,
      fontWeight: ui.FontWeight.w700,
      letterSpacing: 4,
    )..layout(ui.ParagraphConstraints(width: _bakeW));
    canvas.drawParagraph(label, ui.Offset(0, _bakeH - label.height - 14));

    final picture = recorder.endRecording();
    final image = await picture.toImage(_bakeW.toInt(), _bakeH.toInt());
    picture.dispose();
    return image;
  }

  /// 单段居中文本（数字与中文标签共用，字号/颜色/阴影由参数区分）。
  static ui.Paragraph _paragraph(
    String text, {
    required ui.Color color,
    required double fontSize,
    required ui.FontWeight fontWeight,
    double letterSpacing = 0,
    List<ui.Shadow> shadows = const [],
  }) {
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center))
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: fontWeight,
              letterSpacing: letterSpacing,
              shadows: shadows,
            ),
          )
          ..addText(text);
    return builder.build();
  }

  /// 带符号的数值文案：+800 / -1500 / 0（set 为 0 差值时不能写成 -0）。
  static String _signedText(PlateKey key) {
    if (key.amount == 0) return '0';
    return '${key.heal ? '+' : '-'}${key.amount}';
  }

  static String _labelFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage => '伤害',
    LpChangeKind.recover => '回复',
    LpChangeKind.pay => '支付',
    LpChangeKind.set => '变更',
  };

  /// 类型色：伤害/支付红、回复绿、直接改值青。
  static ui.Color _accentFor(LpChangeKind kind) => switch (kind) {
    LpChangeKind.damage || LpChangeKind.pay => CyberPalette.danger,
    LpChangeKind.recover => CyberPalette.heal,
    LpChangeKind.set => CyberPalette.cyan,
  };
}
