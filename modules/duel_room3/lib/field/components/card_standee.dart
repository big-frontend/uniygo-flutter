import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../models/field_layout.dart';
import '../models/standee_state.dart';
import '../util/card_texture_cache.dart';
import '../util/tween_3d.dart';

/// 3D 卡牌：**平铺在格子上**的一张薄卡（卡图/卡背纹理）+ 薄边框 + XYZ 素材。
///
/// 变换约定：
/// - 根组件就在卡面平面上（离地 [Field3DLayout.standeeBaseY]）
/// - 卡面 PlaneMesh 用默认姿态：躺在 XZ 平面、法线 +Y 朝上，纹理 v=0
///   在远端（-Z），所以卡图正着朝相机（相机在 +Z 上方俯视）
/// - 边框是一块更薄的平铺 CuboidMesh，垫在卡面下方 0.008
/// - 卡牌**只有 yaw**（绕 Y 的桌面内旋转）：守备表示横置 90°，见
///   [Field3DLayout.standeeYaw]。没有 pitch/roll——平躺的卡一转就会立起来。
/// - 翻面不靠旋转：把卡沿法线压扁（scale 过 0）再展开，中点换纹理，
///   观感就是「翻了一面」，且翻完卡图不会倒过来。
/// - 里侧表示：纹理换成卡背（不靠旋转，避免翻完 180° 后卡图镜像）
///
/// 注意 vector_math 的 Quaternion.euler(yaw, pitch, roll) 顺序为 Y/X/Z，
/// 角度状态由本类字段 [_yawAngle] 维护（四元数分量不是角度）。
class CardStandee extends Component3D {
  CardStandee({
    required this.slotId,
    required this.code,
    required this.cardPosition,
    required this.role,
    this.overlayCount = 0,
  });

  /// 所属槽位 id（[ZoneSlot3D].id，EMZ 为首个 slotKey）。
  final String slotId;

  /// 卡槽角色。只有怪兽区（含 EMZ）的守备表示才横置，魔陷区/场地魔法区
  /// 即使里侧盖放也始终竖放——见 [Field3DLayout.standeeYaw]。
  final ZoneRole role;

  int code;
  int cardPosition;
  int overlayCount;

  final TweenEngine3D tweens = TweenEngine3D();

  late final UnlitMaterial _frontMaterial;
  late final SpatialMaterial _frameMaterial;
  final List<MeshComponent> _overlaySlabs = [];
  bool _facedown = false;

  /// 销毁/移除中（析构动画播放后置位，控制器据此回收）。
  bool dying = false;

  /// 离场演出中（[playExit] 置位）。控制器在快照 diff 里看到这个标记
  /// 就**不要**再补一次 `die()`——否则飞牌会被原地倒地覆盖掉。
  bool exiting = false;

  /// 当前 yaw（弧度，绕 Y 轴 = 桌面内旋转）。
  ///
  /// 平铺之后**只剩这一个姿态角**：pitch/roll 都是立牌时代的遗产——
  /// 平躺的卡绕 X 转 90° 只会变成一块竖起来的板，而「翻面」改由
  /// [playEntrance] 的 flip 分支用压扁-展开表达。
  double _yawAngle = 0;

  /// 翻面压扁因子（1 = 展开，0 = 只剩一条棱）。只被 [playExit] 的
  /// 回卡组/回额外两条轨迹短暂使用，平时恒为 1。
  double _flipSquash = 1;

  double get _targetYaw => Field3DLayout.standeeYaw(
    cardPosition,
    isMonsterZone: Field3DLayout.isMonsterRole(role),
  );

  void _compose() {
    rotation.setFrom(Quaternion.euler(_yawAngle, 0, 0));
  }

  @override
  Future<void> onLoad() async {
    _facedown = Field3DLayout.isFacedown(cardPosition);
    _yawAngle = _targetYaw;
    _frontMaterial = UnlitMaterial(
      albedoColor: const ui.Color(0xFF8A93A8), // 卡图未加载时的占位色
    );
    _frameMaterial = SpatialMaterial(
      albedoColor: const ui.Color(0xFF161B28),
      metallic: 0.4,
      roughness: 0.5,
    );
    await addAll([
      // 边框：比卡面略大的**平铺**薄板，垫在卡面下方（厚度在 Y 轴）。
      // 竖直立牌时代它是一块立着的板；平铺后必须跟着躺下，否则会看到
      // 一张平躺的卡牌背后戳着一块竖着的黑板。
      MeshComponent(
        mesh: CuboidMesh(
          size: Vector3(
            Field3DLayout.cardW + 0.05,
            Field3DLayout.standeeThickness,
            Field3DLayout.cardH + 0.05,
          ),
          material: _frameMaterial,
        ),
        position: Vector3(0, -0.008, 0),
      ),
      // 卡面：默认姿态（PlaneMesh 本就躺在 XZ 平面、法线 +Y），不要再绕
      // X 转 90°，否则会立起来。
      MeshComponent(
        mesh: PlaneMesh(
          size: Vector2(Field3DLayout.cardW, Field3DLayout.cardH),
          material: _frontMaterial,
        ),
      ),
    ]);
    _compose();
    _syncOverlays();
    _loadTexture();
  }

  void _loadTexture() {
    // 竞态守卫：捕获发起时的 code/facedown 快照，回调到达时状态已变
    // （翻里/换卡）则丢弃本次旧纹理，避免两次在途加载后者覆盖新纹理。
    final requestCode = code;
    final requestFacedown = _facedown;
    bool stale() =>
        dying || _facedown != requestFacedown || code != requestCode;
    if (requestFacedown || requestCode <= 0) {
      CardTextureCache.instance.cardBack().then((t) {
        if (stale()) return;
        _frontMaterial.albedoTexture = t;
        _frontMaterial.albedoColor = const ui.Color(0xFFFFFFFF);
      });
    } else {
      CardTextureCache.instance.ensure(requestCode, (texture) {
        if (stale()) return;
        _frontMaterial.albedoTexture = texture;
        _frontMaterial.albedoColor = const ui.Color(0xFFFFFFFF);
      });
    }
  }

  /// 快照更新：表示形式/素材数/卡号变化。
  void applyCard({
    required int code,
    required int position,
    required int overlayCount,
  }) {
    final prevFacedown = _facedown;
    final prevCode = this.code;
    this.code = code;
    cardPosition = position;
    this.overlayCount = overlayCount;
    _facedown = Field3DLayout.isFacedown(position);
    // 正反面变化或同为表侧但卡号变化（变身/替换类效果，同槽位原地补间）
    // 都要换纹理；里侧恒为卡背，无需因 code 变化重载。
    if (prevFacedown != _facedown || (!_facedown && prevCode != code)) {
      _loadTexture();
    }
    _syncOverlays();
    final targetYaw = _targetYaw;
    if ((targetYaw - _yawAngle).abs() > 1e-3) {
      final from = _yawAngle;
      _yawAngle = targetYaw;
      tweens.addScalar(
        ScalarTween(
          from: from,
          to: targetYaw,
          duration: 0.35,
          apply: (v) {
            _yawAngle = v;
            _compose();
          },
        ),
      );
    }
  }

  void _syncOverlays() {
    // XYZ 素材：真卡是**垫在超量怪兽底下**的一摞，俯视机位只看得到从
    // 卡沿探出来的一圈边。所以这里把素材做成平铺薄片，沿卡牌近端（+Z）
    // 下沿压在第 0.0115 米高度（地砖面板 0.0068 与边框底面 0.016 之间），
    // 露出约 0.14 世界单位 ≈ 24 设计像素的一条边。
    while (_overlaySlabs.length < overlayCount) {
      final i = _overlaySlabs.length;
      // 先给占位色，纹理烘焙好再换——避免首帧出现纯色块。
      final material = UnlitMaterial(albedoColor: const ui.Color(0xFF22405E));
      final slab = MeshComponent(
        mesh: CuboidMesh(
          // 小卡比例（132:176 ≈ 0.75），厚度压在 0.007 免得撑出卡面。
          size: Vector3(0.14, 0.007, 0.20),
          material: material,
        ),
        position: Vector3(
          -0.20 + 0.14 * i,
          -0.019,
          Field3DLayout.cardH / 2 + 0.04,
        ),
        // 轻微扇形展开（绕 Y），读起来是「几张叠着的卡」而不是一条贴纸。
        rotation: Quaternion.euler(-0.10 + 0.07 * i, 0, 0),
      );
      _overlaySlabs.add(slab);
      add(slab);
      CardTextureCache.instance.overlayShard().then((texture) {
        if (!slab.isMounted || dying) return;
        material.albedoTexture = texture;
        material.albedoColor = const ui.Color(0xFFB7C6DA);
      });
    }
    while (_overlaySlabs.length > overlayCount) {
      _overlaySlabs.removeLast().removeFromParent();
    }
  }

  /// 选中/可交互发光描边（null 关闭）。
  void setGlow(ui.Color? color) {
    _frameMaterial.albedoColor = color ?? const ui.Color(0xFF161B28);
  }

  /// 登场动画。
  void playEntrance(StandeeEntrance entrance) {
    switch (entrance) {
      case StandeeEntrance.summon:
        scale.setFrom(Vector3.all(0.01));
        tweens.addVector(
          Vector3Tween(
            from: Vector3.all(0.01),
            to: Vector3.all(1),
            duration: 0.45,
            ease: easeOutBack,
            apply: (v) => scale.setFrom(v),
          ),
        );
      case StandeeEntrance.flip:
        // 平铺卡的「翻面」= 沿卡面法线压扁再展开（scale.z 过 0），
        // 不是把卡立起来绕 Y 转 180°——俯视机位下那样只是原地打转，
        // 完全看不出翻了一面。中点换纹理，观感就是「翻开」。
        scale.setFrom(Vector3.all(1));
        tweens.addScalar(
          ScalarTween(
            from: 1,
            to: 0.02,
            duration: 0.18,
            ease: easeInOutCubic,
            apply: (v) => scale.setFrom(Vector3(1, 1, v)),
            onComplete: () {
              _facedown = false;
              _loadTexture();
              tweens.addScalar(
                ScalarTween(
                  from: 0.02,
                  to: 1,
                  duration: 0.18,
                  ease: easeInOutCubic,
                  apply: (v) => scale.setFrom(Vector3(1, 1, v)),
                ),
              );
            },
          ),
        );
      case StandeeEntrance.set:
      case StandeeEntrance.appear:
        scale.setFrom(Vector3.all(0.01));
        tweens.addVector(
          Vector3Tween(
            from: Vector3.all(0.01),
            to: Vector3.all(1),
            duration: 0.3,
            ease: easeOutCubic,
            apply: (v) => scale.setFrom(v),
          ),
        );
    }
  }

  /// 攻击前扑：向 [target] 冲刺大半距离后返回，命中瞬间回调。
  ///
  /// 时长按设计稿 `03 动效时间轴` 第 07 行：**冲刺 180ms + 命中滑退 220ms**。
  /// 冲刺用 `easeInCubic`（越接近目标越快，才有"扑上去"的加速感），
  /// 滑退用 `easeOutCubic`（被打退后逐渐收住）。
  ///
  /// 平铺卡是**贴着地面滑**的，两张卡同高（0.03）重叠会穿插，所以冲刺
  /// 带 0.28 的弧高——像被拎起来扑过去再落回格子，和立牌时代的直冲
  /// 观感等价但不会破面。
  void lunge(Vector3 target, {void Function()? onImpact}) {
    final from = position.clone();
    final hit = from + (target - from) * 0.72;
    tweens.addVector(
      Vector3Tween(
        from: from,
        to: hit,
        duration: 0.18,
        arcHeight: 0.28,
        ease: easeInCubic,
        apply: (v) => position.setFrom(v),
        onComplete: () {
          onImpact?.call();
          tweens.addVector(
            Vector3Tween(
              from: hit,
              to: from,
              duration: 0.22,
              arcHeight: 0.12,
              ease: easeOutCubic,
              apply: (v) => position.setFrom(v),
            ),
          );
        },
      ),
    );
  }

  /// 破坏动画：原地缩没 + 轻微上浮自转，完成后回调（控制器移除组件）。
  ///
  /// 平铺卡**不能后仰倒地**——它就躺在场地上。用 0.45s 的「缩到 0.01 +
  /// 上浮 0.16 + 自转 0.45rad」表达卡被破坏后消失，和送墓的抛物线
  /// 区分开（那条是飞向墓地槽位，不是原地没）。
  void die({void Function()? onDone}) {
    dying = true;
    final fromY = position.y;
    tweens.addVector(
      Vector3Tween(
        from: position.clone(),
        to: position.clone()..y = fromY + 0.16,
        duration: 0.45,
        ease: easeOutCubic,
        apply: (v) => position.setFrom(v),
        onComplete: onDone,
      ),
    );
    tweens.addVector(
      Vector3Tween(
        from: scale.clone(),
        to: Vector3.all(0.01),
        duration: 0.45,
        ease: easeOutCubic,
        apply: (v) => scale.setFrom(v),
      ),
    );
    final fromYaw = _yawAngle;
    tweens.addScalar(
      ScalarTween(
        from: fromYaw,
        to: fromYaw + 0.45,
        duration: 0.45,
        ease: easeOutCubic,
        apply: (v) {
          _yawAngle = v;
          _compose();
        },
      ),
    );
  }

  /// 离场演出（设计稿 `03 动效时间轴` 第 02/04/05 行）。
  ///
  /// 三条共用一个入口，但时长/缓动/收尾完全不同：
  /// - [StandeeExit.grave]：**240ms** `easeOutCubic` 抛物线（弧高 120px）
  ///   飞向墓地槽位，同时缩至 **60%**；落地闪光由调用方在 [onDone] 里补
  ///   `playGraveLanding`
  /// - [StandeeExit.deck]：**260ms** `easeInCubic` 逆向收束回卡组，分两段
  ///   各 130ms 翻到卡背（见 [flipToBack]：压扁 → 换纹理 → 展开）
  /// - [StandeeExit.extra]：**260ms** `easeInCubic` 直飞，同样翻到卡背
  ///   （里侧入场），收束到 62%
  ///
  /// 完成后**不自动移除**，由 [onDone] 的调用方决定（送墓要等闪光播完）。
  void playExit(StandeeExit exit, Vector3 target, {void Function()? onDone}) {
    if (exiting || dying) return;
    exiting = true;
    final from = position.clone();
    final fromScale = scale.clone();

    // 共用：位移补间（结束后回调）
    //
    // 缩放拆成「整体比例 × 翻面压扁」两路：整体比例由这里补间，
    // 翻面压扁（[_flipSquash]）由 [flipToBack] 写，应用时相乘。
    // 两条补间各自只管自己的因子，不会互相覆盖。
    void move({
      required double duration,
      double arcHeight = 0,
      required EaseFn ease,
      required double endScale,
    }) {
      tweens.addVector(
        Vector3Tween(
          from: from,
          to: target,
          duration: duration,
          arcHeight: arcHeight,
          ease: ease,
          apply: (v) => position.setFrom(v),
          onComplete: onDone,
        ),
      );
      tweens.addVector(
        Vector3Tween(
          from: fromScale,
          to: Vector3.all(endScale),
          duration: duration,
          ease: ease,
          apply: (v) => scale.setFrom(Vector3(v.x, v.y, v.z * _flipSquash)),
        ),
      );
    }

    /// 卡背朝上：两段各 [half] 秒的压扁-展开，中点换纹理。
    ///
    /// 平铺卡翻面既不能绕 Y（那只是原地转圈），也不该真绕 X 转 180°
    /// （转完卡图会倒过来），所以沿法线压扁到 0 再展开——观感就是
    /// 「把卡翻开了一面」。因子乘进 [move] 的整体缩放里，不抢 scale。
    void flipToBack(double half) {
      tweens.addScalar(
        ScalarTween(
          from: 1,
          to: 0,
          duration: half,
          ease: easeInOutCubic,
          apply: (v) => _flipSquash = v,
          onComplete: () {
            _facedown = true;
            _loadTexture();
            tweens.addScalar(
              ScalarTween(
                from: 0,
                to: 1,
                duration: half,
                ease: easeInOutCubic,
                apply: (v) => _flipSquash = v,
              ),
            );
          },
        ),
      );
    }

    switch (exit) {
      case StandeeExit.grave:
        move(
          duration: 0.24,
          // 弧高 120px（设计稿 f10 规格块）→ 世界单位
          arcHeight: 120 / Field3DLayout.designPxPerUnit,
          ease: easeOutCubic,
          endScale: 0.60,
        );
      case StandeeExit.deck:
        move(duration: 0.26, ease: easeInCubic, endScale: 0.55);
        flipToBack(0.13);
      case StandeeExit.extra:
        move(duration: 0.26, ease: easeInCubic, endScale: 0.62);
        flipToBack(0.13);
    }
  }

  /// 受击滑退（设计稿 `03 动效时间轴` 第 07 行「命中 220ms」）。
  ///
  /// 被攻击方沿 [awayDir] 水平方向被顶开 [distance] 后**弹回原位**——
  /// 220ms 是「命中反应」的总时长，不是位移时长：前段被推、后段收住，
  /// 用一条 `sin(πt)` 的标量补间一次走完，结束时严格回到起点。
  void shove(
    Vector3 awayDir, {
    double distance = 0.30,
    double duration = 0.22,
  }) {
    // 已在离场/破坏演出中的卡不要再叠一条位移补间（两个补间会互相覆盖，
    // 卡片会在两条轨迹之间抖）。
    if (dying || exiting) return;
    final dir = Vector3(awayDir.x, 0, awayDir.z);
    if (dir.length < 1e-4) return;
    dir.normalize();
    final base = position.clone();
    tweens.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: duration,
        apply: (t) {
          position.setFrom(base + dir * (math.sin(math.pi * t) * distance));
        },
        onComplete: () => position.setFrom(base),
      ),
    );
  }

  /// 飞向指定世界点（回手等弧线飞行），完成后回调。
  ///
  /// 设计稿里的三种离场请走 [playExit]——它带轨迹语义（抛物线/收束/变暗），
  /// 这个方法只是通用的"飞到某点并缩小"。
  void flyTo(
    Vector3 target, {
    double arcHeight = 1.2,
    void Function()? onDone,
  }) {
    tweens.addVector(
      Vector3Tween(
        from: position.clone(),
        to: target,
        duration: 0.45,
        arcHeight: arcHeight,
        apply: (v) => position.setFrom(v),
        onComplete: onDone,
      ),
    );
    tweens.addVector(
      Vector3Tween(
        from: scale.clone(),
        to: Vector3.all(0.4),
        duration: 0.45,
        apply: (v) => scale.setFrom(v),
      ),
    );
  }

  /// 命中检测用的世界空间 AABB（平铺卡的占地范围）。
  ///
  /// 卡躺在 XZ 平面：X 方向是 [Field3DLayout.cardW]、Z 方向是
  /// [Field3DLayout.cardH]，Y 只剩一层厚度——但拾取不能真按 0.02 给，
  /// 那样俯视点击极难命中，所以 Y 向留 ±0.1 的容差。
  Aabb3 hitAabb() {
    final w = Field3DLayout.cardW * scale.x;
    final d = Field3DLayout.cardH * scale.z;
    final isDefense = _targetYaw.abs() > 0.1;
    // 守备表示绕 Y 转了 90°：X/Z 的占地互换。
    final halfX = (isDefense ? d : w) / 2;
    final halfZ = (isDefense ? w : d) / 2;
    return Aabb3.minMax(
      Vector3(position.x - halfX, position.y - 0.1, position.z - halfZ),
      Vector3(position.x + halfX, position.y + 0.1, position.z + halfZ),
    );
  }

  @override
  void update(double dt) {
    tweens.tick(dt);
  }

  @override
  void onRemove() {
    tweens.clear();
    super.onRemove();
  }
}
