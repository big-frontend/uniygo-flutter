import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../models/field_layout.dart';
import '../util/card_texture_cache.dart';
import '../util/tween_3d.dart';

/// 一次飞牌（一条 [CardMoveFlightComponent.fly]）的运行时状态。
///
/// 每条自带 MeshComponent + 材质、各自一条补间链：同一组件要能同时承载
/// 「对方盖卡送墓」和「我方怪兽换位」两拨各飞各的，互不干扰。
class _Flight {
  _Flight(this.quad, this.material);

  final MeshComponent quad;
  final UnlitMaterial material;

  /// 是否已挂进组件树。错位等待（stagger）期间**故意不挂**，见
  /// [CardMoveFlightComponent.fly] 里的说明。
  bool mounted = false;

  /// 已收尾摘牌：置位后所有回调都不许再写这个组件（它可能已经不在树上）。
  bool done = false;

  /// 是否已贴上有效纹理：卡图未命中时先用卡背垫着，卡图到了再覆盖。
  bool textured = false;
}

/// 任意卡牌移动的飞牌演出：**3D 世界坐标 + 平铺卡面**版的三段式飞行。
///
/// 为什么单独做成一个 fx 组件，而不是塞进 EffectsManager：
/// 飞牌是纯粹的「布局 → 布局」几何动画，输入只有起终点、卡号、朝向、
/// 时长和错位，既不需要读 provider，也不需要粒子 / 伤害数字 / 召唤门
/// 这些总控能力。拆成独立组件后，任何手里有相机的地方（对局场景、预览页、
/// 以后的观战页）都能自己 new 一个挂进 world，不必先造一个 EffectsManager。
///
/// 与 duel_room1 的 CardFlightComponent 的关系：那边是 **2D 屏幕空间**的
/// SpriteComponent（屏幕矩形 → 屏幕矩形列表），这边是 **3D 世界坐标**的
/// 一张平铺卡面。卡在场地里本来就是躺着的一张薄卡（见
/// [Field3DLayout.cardBaseY]），飞起来也必须保持这个语言——立成面向相机的
/// 竖片会和起点/终点那两张躺着的卡完全对不上。
///
/// 那 [camera] 用来干什么：只取**方位角**把卡面绕 Y 转正，不做整个
/// billboard。PlaneMesh 的 v=0 在 -Z 侧（贴图上边），把 -Z 转到「背离
/// 相机」的水平方向，卡图的上边就恒指向屏幕上方；相机环绕（绕到场地
/// 侧面）时，飞行中的卡面不会跟着歪成侧对镜头。法线始终是 +Y，卡仍然
/// 是躺着的。
///
/// 三段式（节奏对齐设计稿「03 动效时间轴」的 320ms 抽牌）：
/// 1) **弹起 30%**：从起点抬升，略向目标方向前移一点（纯垂直抬升在长距离
///    移动时看不出「在往哪飞」）；
/// 2) **悬停 25%**：原地轻轻鼓一下（缩放脉冲），把这段节拍填住，避免卡片
///    在空中「卡住不动」；
/// 3) **滑向目标 45%**：弧线（弧高 [arcHeight]）+ 缩小到 [endScale]，
///    落地即收。
///
/// 同一组件可并发承载多条飞行：每条飞完自己 `removeFromParent`；本组件
/// 整体被摘掉时则由 flame 的组件树递归清理，调用方不必手动记账。
class CardMoveFlightComponent extends Component3D {
  CardMoveFlightComponent({required this.camera});

  /// 相机（世界坐标）：只用来算「卡面朝屏幕上方」的 yaw。
  final CameraComponent3D camera;

  /// 第三段（滑向目标）的弧高，世界单位。
  ///
  /// 比卡宽（[Field3DLayout.cardW] = 0.66）还高一点：0.3 左右的弧在俯视
  /// 机位下几乎读不出「抛出去」，只有明显高出场地一截才看得出是抛物线。
  static const double arcHeight = 0.6;

  /// 弹起段抬升的高度（世界单位）。
  static const double hoverLift = 0.30;

  /// 收尾缩放：1 → 0.55。是「被放进目标格」，不是「炸掉」，别收得只剩点。
  static const double endScale = 0.55;

  /// 弹起段向目标方向前移的比例。
  static const double _hoverDrift = 0.15;

  /// 三段时长比例：弹起 30% / 悬停 25% / 滑入 45%。
  static const double _riseRatio = 0.30;
  static const double _hoverRatio = 0.25;
  static const double _slideRatio = 0.45;

  /// 悬停脉冲的缩放幅度：1 → 1.06 → 1（只鼓不缩，收尾的缩小归第三段）。
  static const double _hoverPulse = 0.06;

  /// 时长下限：duration <= 0 时补间会在一次 tick 里直接走完，onComplete
  /// 链会退化成「一帧一闪」，而这类演出的语义是「有过程地飞过去」，所以
  /// 给一个极短但不为零的下限兜底。
  static const double _minDuration = 0.02;

  /// 卡图未就绪时的占位色（与 CardComponent 的占位灰同色）。
  static const ui.Color _placeholderColor = ui.Color(0xFF8A93A8);

  /// 补间引擎：组件自持，在 [update] 里 tick（见 util/tween_3d.dart 的
  /// 设计说明——flame_3d 没有补间层，几十个瞬时特效共用一次遍历即可）。
  final TweenEngine3D _engine = TweenEngine3D();

  /// 在飞的全部卡片（错位等待中的也算）。
  final List<_Flight> _flights = [];

  /// 正在飞的张数（含错位等待中的）。
  int get activeCount => _flights.length;

  /// 让一张牌从 [from] 飞到 [to]（都是**世界坐标**，一般取
  /// [Field3DLayout.cardCenter] 那种卡中心点）。
  ///
  /// - [code]：卡号；<= 0 视为「没有卡图」，直接显示卡背。
  /// - [faceDown]：里侧。为 true 时不管有没有卡号都显示卡背。
  /// - [duration]：单张总时长，三段按 30% / 25% / 45% 切分。
  /// - [stagger]：错位延迟（第 i 张比第 i-1 张晚这么久起飞）。
  ///
  /// 一次性调用即可，不需要 await：纹理是异步的，但**不能**让飞行等纹理
  /// ——0.3s 的演出等一次卡图网络请求就彻底断节奏了，没命中就先显示占位
  /// 灰/卡背。
  void fly({
    required Vector3 from,
    required Vector3 to,
    int code = 0,
    bool faceDown = false,
    double duration = 0.32,
    double stagger = 0,
  }) {
    final total = duration > _minDuration ? duration : _minDuration;
    final delay = stagger > 0 ? stagger : 0.0;

    final material = UnlitMaterial(albedoColor: _placeholderColor);
    final flight = _Flight(
      MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
          material: material,
        ),
        // 起点就压在 [from] 上：观感是「场上那张卡被拎起来」，而不是在
        // 半空中凭空长出一张牌。
        position: from.clone(),
      ),
      material,
    );
    _flights.add(flight);
    _bindTexture(flight, code: code, faceDown: faceDown);

    // 悬停点：抬升 + 朝目标方向飘一小段（见类注释里「弹起」段的说明）。
    final hover = Vector3(
      from.x + (to.x - from.x) * _hoverDrift,
      from.y + hoverLift,
      from.z + (to.z - from.z) * _hoverDrift,
    );
    final rise = total * _riseRatio;
    final hoverTime = total * _hoverRatio;
    final slide = total * _slideRatio;
    final target = to.clone();

    /// 阶段 3：弧线滑向目标 + 缩小到 [endScale]。
    void startSlide() {
      _engine.addVector(
        Vector3Tween(
          from: hover.clone(),
          to: target,
          duration: slide,
          arcHeight: arcHeight,
          ease: easeInOutCubic,
          apply: (v) => flight.quad.position.setFrom(v),
          onComplete: () => _removeFlight(flight),
        ),
      );
      _engine.addVector(
        Vector3Tween(
          from: Vector3.all(1),
          to: Vector3.all(endScale),
          duration: slide,
          ease: easeInOutCubic,
          apply: (v) {
            if (flight.done) return;
            flight.quad.scale.setFrom(v);
          },
        ),
      );
    }

    /// 阶段 2：悬停脉冲。用一条 sin 曲线一次成型（起止都是 1.0），不链两条
    /// 补间——脉冲的首尾值相同，链式写法只会多两次对象分配和一次回调跳转。
    void startHover() {
      _engine.addScalar(
        ScalarTween(
          from: 0,
          to: 1,
          duration: hoverTime,
          ease: easeLinear,
          apply: (t) {
            if (flight.done) return;
            flight.quad.scale.setFrom(
              Vector3.all(1 + _hoverPulse * math.sin(t * math.pi)),
            );
          },
          onComplete: startSlide,
        ),
      );
    }

    /// 阶段 1：弹起（抬升 + 朝目标前移）。
    void startRise() {
      _engine.addVector(
        Vector3Tween(
          from: from.clone(),
          to: hover,
          duration: rise,
          ease: easeOutCubic,
          apply: (v) => flight.quad.position.setFrom(v),
          onComplete: startHover,
        ),
      );
    }

    // 错位等待期间**不挂树**：挂了就得再造一套「不可见」的表达（scale=0
    // 或 albedoColor 透明），而 alpha 会被异步到达的纹理覆盖掉，反而更脆。
    // 等到真正起飞再挂，卡片一进树就是第一个可见帧。
    _delay(delay, () {
      if (flight.done) return;
      flight.mounted = true;
      add(flight.quad);
      startRise();
    });
  }

  @override
  void update(double dt) {
    super.update(dt);
    _engine.tick(dt);
    // 平铺 billboard：只转 yaw。卡面法线保持 +Y（躺着），把贴图上边
    // （PlaneMesh 的 -Z 侧）转到背离相机的水平方向，卡图就恒在屏幕上
    // 「正着」；相机环绕到侧面时也不会读成歪的。
    final camPos = camera.position;
    for (final flight in _flights) {
      if (!flight.mounted || flight.done) continue;
      final world = _worldPositionOf(flight.quad);
      final dx = camPos.x - world.x;
      final dz = camPos.z - world.z;
      // 卡正好在相机正下方时水平方向没有定义，保持上一帧朝向即可。
      if (dx.abs() < 1e-5 && dz.abs() < 1e-5) continue;
      flight.quad.rotation.setFrom(Quaternion.euler(math.atan2(dx, dz), 0, 0));
    }
  }

  @override
  void onRemove() {
    // 组件被摘掉就一律清空：引擎不再 tick，残留的 onComplete 链永远不会跑。
    // 已经挂树的卡片随本组件一起被 flame 的组件树摘除，不必逐个
    // removeFromParent（那反而会在父组件拆除过程中重复改子节点集合）；
    // 这里只把状态钉死，防止迟到的纹理回调写已拆掉的组件。
    _engine.clear();
    for (final flight in _flights) {
      flight.done = true;
    }
    _flights.clear();
    super.onRemove();
  }

  // ───────────────────────── 内部 ─────────────────────────

  void _removeFlight(_Flight flight) {
    if (flight.done) return;
    flight.done = true;
    if (flight.mounted) {
      flight.mounted = false;
      flight.quad.removeFromParent();
    }
    _flights.remove(flight);
  }

  /// 贴纹理：卡背走 [CardTextureCache.cardBack]，卡面走
  /// [CardTextureCache.ensure]。
  ///
  /// 卡图**只取缓存**（ensure 命中时同步回调，多数情况同帧生效）；没命中就
  /// 先挂卡背、命中后再覆盖——飞行是 0.3s 级别的瞬时演出，等网络等于没演出。
  void _bindTexture(
    _Flight flight, {
    required int code,
    required bool faceDown,
  }) {
    if (!faceDown && code > 0) {
      CardTextureCache.instance.ensure(
        code,
        (texture) => _applyTexture(flight, texture),
      );
      // 兜底：卡图没命中时先飞卡背，别让一张灰片横穿场地。
      CardTextureCache.instance.cardBack().then(
        (texture) => _applyTexture(flight, texture, fallback: true),
      );
      return;
    }
    CardTextureCache.instance.cardBack().then(
      (texture) => _applyTexture(flight, texture),
    );
  }

  void _applyTexture(
    _Flight flight,
    ImageTexture texture, {
    bool fallback = false,
  }) {
    if (flight.done) return;
    // 兜底纹理不许覆盖已经贴上的卡面（卡图可能比卡背先到，也可能后到）。
    if (fallback && flight.textured) return;
    flight.textured = true;
    flight.material
      // 占位色是乘在贴图上的：贴上纹理后必须刷回白，否则整张卡被压暗。
      ..albedoColor = const ui.Color(0xFFFFFFFF)
      ..albedoTexture = texture;
  }

  /// 卡片的**世界**坐标：相机位置也在世界空间，两者必须同坐标系比较。
  ///
  /// 本组件约定挂在世界原点（此时局部坐标 = 世界坐标），但仍然按世界矩阵
  /// 取——将来被塞进带位移的父节点时，yaw 才不会整体错位。
  final Vector3 _scratchWorld = Vector3.zero();

  Vector3 _worldPositionOf(Component3D component) {
    final storage = component.worldTransformMatrix.storage;
    return _scratchWorld..setValues(storage[12], storage[13], storage[14]);
  }

  /// [seconds] 秒后执行 [fn]（借道补间引擎的空标量补间，不再单开计时器）。
  void _delay(double seconds, void Function() fn) {
    if (seconds <= 0) {
      fn();
      return;
    }
    _engine.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: seconds,
        apply: (_) {},
        onComplete: fn,
      ),
    );
  }
}
