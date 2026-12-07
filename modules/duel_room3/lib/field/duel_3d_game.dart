import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame_3d/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/game.dart';
import 'package:flame_3d/graphics.dart';

import '../theme/cyber_palette.dart';
import '../theme/cyber_skin.dart';
import 'components/arena_component.dart';
import 'package:duelink/duelink.dart' show DuelPhase;
import 'components/camera_rig.dart';
import 'models/card_menu_request.dart';
import 'fx/battle_panel_component.dart';
import 'fx/card_move_flight_component.dart';
import 'fx/lp_toast_component.dart';
import 'components/card/card_badges.dart';
import 'components/debug/camera_debug_control.dart';
import 'components/center_timer_component.dart';
import 'components/hand_fan/hand_fan_component.dart';
import 'components/hand_fan/hand_fan_geometry.dart';
import 'components/phase_rail/phase_rail_component.dart';
import 'components/phase_rail/phase_rail_geometry.dart';
import 'components/player_status/player_status_component.dart';
import 'components/zone/zone_grid_component.dart';
import 'fx/digit_atlas.dart';
import 'fx/effects_manager.dart';
import 'models/field_layout.dart';
import 'package:duel_room3/field/util/hud.dart';

import 'components/player_status/player_status_spec.dart';
import 'components/card/card_state.dart';
import 'util/card_texture_cache.dart';
import 'util/raycast_3d.dart';

/// 决斗 3D 场景主 Game（纯 flame_3d 单层渲染）。
///
/// 职责：场景装配（竞技场/地砖/灯光）、相机运镜驱动、屏幕点击 →
/// 射线拾取分发。不 import Riverpod / biz —— 由页面侧 Duel3DBridge
/// 把状态快照翻译成指令调进来。
class Duel3DGame extends FlameGame3D<World3D, CameraComponent3D> {
  Duel3DGame({required this.myController, this.enableCameraDebug = false})
    : slots = Field3DLayout.buildSlots(myController),
      super(
        world: World3D(),
        camera: CameraComponent3D(
          position: Field3DLayout.defaultCameraPosition.clone(),
          target: Field3DLayout.defaultCameraTarget.clone(),
          fovY: Field3DLayout.defaultFovY,
        ),
      );

  /// 己方 controller（0/1）。离场落点按它区分己方/对方的侧区槽位。
  final int myController;

  /// 是否显示相机调试罗盘（左上角的相机 XYZ 轴）。环视能力始终可用。
  final bool enableCameraDebug;

  /// 相机调试（罗盘 + 环视）：随场景装配，其他页面也可直接拿来用。
  late final CameraDebugControl cameraDebug;

  /// 环视控制（拖拽 / 滚轮 / 按钮改机位）。
  CameraDebugControl get orbit => cameraDebug;

  /// 回默认机位，并让环视控制重新反解球坐标。
  void resetCamera() {
    cameraRig.snapToDefault(camera);
    cameraDebug.markUnsynced();
  }

  /// 全部 32 个卡槽（布局期确定，整场复用）。
  final List<ZoneSlot3D> slots;

  final CameraRig cameraRig = CameraRig();

  late final ZoneGridComponent zoneGrid;
  late final EffectsManager effects;

  /// 己方手牌扇形（屏幕底部，可点）。
  late final HandFanComponent handFanSelf;

  /// 对方手牌扇形（屏幕顶部，仅露卡背，不可点）。
  late final HandFanComponent handFanOpp;

  /// 右侧竖排阶段导轨。
  late final PhaseRailComponent phaseRail;

  /// 对方名牌（左上，品红）：`名字 · LP 8000`。
  ///
  /// 世界锚定：平铺在对方额外卡组区外侧边界之外，文案由 [oppLabel] 喂。
  late final PlayerStatusComponent oppPlate;

  /// 我方名牌（左下，青）。
  late final PlayerStatusComponent selfPlate;

  /// LP 变动弹出的伤害/回复/支付数字牌（两侧各一块）。
  late final LpToastComponent lpToast;

  /// 任意卡牌移动的飞牌演出（回手/上场等，除离场三轨迹外的移动）。
  late final CardMoveFlightComponent cardMoveFlight;

  /// 战斗演出信息牌（攻击/被攻击时弹攻守双方的名牌 + ATK/DEF）。
  late final BattlePanelComponent battlePanel;

  /// 两块额外怪兽区之间的回合倒计时（悬在场地中线之上）。
  late final CenterTimerComponent centerTimer;

  /// 倒计时文案（可能早于场景装配到达，先缓存）。
  String _pendingTimer = '';
  bool _pendingTimerMine = true;

  /// 更新中央倒计时（mm:ss），[mine] 决定青/品红。
  void setTimer(String label, {bool mine = true}) {
    _pendingTimer = label;
    _pendingTimerMine = mine;
    if (!_sceneReady) return;
    centerTimer
      ..setLabel(label)
      ..setMine(mine);
  }

  /// 两块名牌的文案。先存在 game 上：名牌要等 onLoad 才装配，而桥接层
  /// / 预览页在装配前也可能先喂一次文案。
  String _selfLabel = defaultSelfLabel;
  String _oppLabel = defaultOppLabel;

  /// 我方名牌默认文案（对局开始前；桥接层随后会写入真实 LP）。
  static const String defaultSelfLabel = 'DUELIST  ·  LP 8000';

  /// 对方名牌默认文案。
  static const String defaultOppLabel = 'NEON_RIVAL  ·  LP 8000';

  /// 我方名牌文案（名字 · LP 8000）。由 Duel3DBridge 按快照更新。
  ///
  /// 内容真的变化时才重烘焙纹理（LP 每回合都在变，但一帧里不会）。
  String get selfLabel => _selfLabel;

  set selfLabel(String value) {
    if (value == _selfLabel) return;
    _selfLabel = value;
    if (_sceneReady) selfPlate.label = value;
  }

  /// 对方名牌文案。
  String get oppLabel => _oppLabel;

  set oppLabel(String value) {
    if (value == _oppLabel) return;
    _oppLabel = value;
    if (_sceneReady) oppPlate.label = value;
  }

  /// 卡槽 key → 立牌点击回调（优先于地砖点击）。由桥接层设置。
  void Function(String zoneKey)? onFieldCardTap;

  /// 卡槽点击回调（参数为 [ZoneSlot3D.id]）。由桥接层设置。
  void Function(String slotId)? onSlotTap;

  /// 手牌点击回调：`(手牌下标, 卡号)`。由桥接层设置。
  void Function(int sequence, int code)? onHandCardTap;

  /// 对方手牌点击回调：(下标, 卡号)。对方手牌只画卡背，但点击要能弹
  /// 检查器/张数信息，所以同样参与拾取。
  void Function(int sequence, int code)? onOpponentHandTap;

  /// 回合导轨点击回调：参数是阶段行号（0 = 抽卡 … 5 = 结束）。
  ///
  /// 只有 [canTapPhase] 为 true（我方回合）时才会触发。
  void Function(int phaseIndex)? onPhaseTap;

  /// 是否允许点导轨切阶段：由页面按「是否轮到我」每帧写入。
  bool canTapPhase = false;

  /// 全局只初始化一次的 GpuBackend（幂等，cardlive 模式）：
  /// 渲染前必须预载全部 .shaderbundle，否则首帧材质抛异常。
  static Future<void>? _gpuBackendReady;

  /// 场景是否完成装配（onLoad 完成前 update 不得触碰 late 字段）。
  bool _sceneReady = false;

  /// 卡片菜单（用 flame overlay 渲染）。
  ///
  /// 3D 场景只负责「现在要显示哪个菜单 + 菜单锚在哪」，具体长什么样交给
  /// 页面注册的 overlay builder（见 page 的 overlayBuilderMap）。
  static const cardMenuOverlay = 'card_menu';

  /// 当前打开的卡片菜单；null = 关闭。
  final ValueNotifier<CardMenuRequest?> cardMenu = ValueNotifier(null);

  /// 打开菜单。[handIndex] 非空表示来自手牌，会每帧跟随该卡的投影位置。
  void openCardMenu(CardMenuRequest request) {
    // 注意：注册 builder 只是「定义」overlay，还要 add 才会挂上树。
    if (!overlays.isActive(cardMenuOverlay)) overlays.add(cardMenuOverlay);
    cardMenu.value = request;
  }

  void closeCardMenu() {
    if (cardMenu.value == null) return;
    cardMenu.value = null;
    if (overlays.isActive(cardMenuOverlay)) overlays.remove(cardMenuOverlay);
  }

  /// 手牌菜单跟随：扇形重排时锚点跟着卡走（overlay 会随 notifier 重排）。
  void _followCardMenu() {
    final request = cardMenu.value;
    final index = request == null ? null : request.handIndex;
    if (index == null) return;
    final projected = handCardScreenCenter(index, Size(size.x, size.y));
    if (projected == null) return;
    final anchor = Offset(projected.x.toDouble(), projected.y.toDouble());
    if ((anchor - request!.anchor).distance < 2) return;
    cardMenu.value = request.copyWith(anchor: anchor);
  }

  /// 最近一次 [handleTap] 的命中结果（调试用）。
  ///
  /// 形如 hand:3 / card:0_4_0 / slot:self_m_1 / rail:2 / none。页面可以显示它
  /// 来确认「点击到底有没有到达 3D 场景」——点了没反应既可能是没拾取到，
  /// 也可能是拾取到了但菜单没弹出来。
  String? lastTapResult;

  /// 点击的**全局**坐标（页面用它把菜单锚到点击点 / 卡上）。
  ///
  /// 走 flame 的 [TapCallbacks] 而不是在页面上套 GestureDetector：GameWidget
  /// 内部的 RenderGameWidget 会以 opaque 行为参与命中测试，页面级的
  /// GestureDetector 在部分设备/输入法下会抢不到手势，表现为「点卡没反应」。
  /// 这里由 flame 自己分发，页面只需要接回调。
  void Function(Offset localPosition)? onTapLocal;

  /// onLoad 完成信号：桥接层（Duel3DBridge）与点击拾取经此过闸，
  /// 避免 zoneGrid/effects 等 late 字段在装配前被触碰
  /// （进房瞬间服务器连发 MSG_START/MSG_UPDATE_DATA 时必现 LateError）。
  final Completer<void> _readyCompleter = Completer<void>();

  /// 场景装配完成（onLoad 结束）后完成。
  ///（命名避开 FlameGame.ready 生命周期方法。）
  Future<void> get sceneReady => _readyCompleter.future;

  /// 供页面层等待：GpuBackend 就绪后再挂载 GameWidget，
  /// 避免首帧渲染时 shader 尚未加载（Failed to initialize ShaderLibrary）。
  ///
  /// 注意：`GpuBackend.initialize()` 会预载 AssetManifest 中**所有**
  /// `.shaderbundle`，所以 3D 房间的依赖里不要引入会生成 shaderbundle 的
  /// 其它 3D 包；版本不匹配的 bundle 会让整个初始化直接抛
  /// `Failed to initialize ShaderLibrary`（曾由未使用的 flutter_scene 引起）。
  /// 失败后清空缓存允许重试（旧实现把失败 Future 缓存整个进程，
  /// 重进房间也无法恢复）。
  static Future<void> ensureGpuBackend() {
    final cached = _gpuBackendReady;
    if (cached != null) return cached;
    final future = GpuBackend.initialize();
    _gpuBackendReady = future;
    // 失败时复位缓存（不吞错：原 Future 仍以错误完成，调用方照常 catch）。
    future.catchError((_) {
      _gpuBackendReady = null;
      return null;
    });
    return future;
  }

  @override
  Color backgroundColor() => CyberPalette.voidBlack;

  /// 视口尺寸变化时重算透视 fovY（见 [Field3DLayout.fovYForAspect]）。
  ///
  /// 机位/俯角是设计稿反解出来的常量，**只有 fovY 随画幅变**：16:9 时
  /// 等于设计稿，手机 20:9 时场地放大到竖屏占比 72%（否则真机上场地
  /// 只占屏宽 43%，看起来又小又平）。用 `size` 而不是
  /// `camera.viewport.virtualSize`，避免相机还没响应 resize 时读旧值。
  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _applyFraming(size);
  }

  void _applyFraming(Vector2 size) {
    if (size.x <= 0 || size.y <= 0) return;
    final aspect = size.x / size.y;
    final fov = Field3DLayout.fovYForAspect(aspect);
    if ((camera.fovY - fov).abs() > 0.01) camera.fovY = fov;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await ensureGpuBackend();
    _applyFraming(size);
    zoneGrid = ZoneGridComponent(slots: slots, myController: myController);
    // 点击链：卡片自己判命中 → 场上层翻成卡槽 key → 这里转给页面。
    // 用闭包读 `onFieldCardTap`：页面是在本类构造完之后才设置它的。
    zoneGrid.onCardTap = (key) => onFieldCardTap?.call(key);
    effects = EffectsManager(camera: camera);

    // ── HUD 装配 ────────────────────────────────────────────────
    // 所有面板都**世界锚定**：直接摆在场地坐标系里，跟随场地一起透视。
    // 「设计画布中心 = 局部原点」为准，所以设计稿的 1600×900 坐标可以
    // 直接换算，不用关心相机机位。
    // HUD 世界里「1 设计 px 值多少世界单位」。注意：这个值在 onLoad 时
    // 一次性算好并交给子组件，所以 fovY 之后必须保持稳定——目前
    // `Field3DLayout.fovYForAspect` 恒等于 `defaultFovY`（见该函数说明），
    // 满足这个前提。将来若让 fovY 随画幅变，需要在这里同步改子组件的
    // worldPerDesignPx（并重烘焙纹理）。
    // 手牌也是**世界锚定**：**平铺**在场地前/后缘外的桌面上（俯视机位下
    // 竖着的卡面只剩一条缝，看不到卡面）。
    // 1 设计 px = 7.2mm → 扇形盒 2.85×1.15 世界单位（卡宽 0.64 ≈ 场地卡 0.62，
    // 比原来大 20%）。
    // 机位还原到设计稿距离后整体缩了 14%，手牌按同样比例补回来，
    // 屏幕上的观感与拉近机位时一致（卡宽 ≈ 0.75 世界单位）。
    const handWpp = 0.0084;
    // 平铺在桌面上（俯视机位下竖直卡面只剩一条缝，看不到）。
    // 贴到画面最底/最顶：y 压到 0.10、z 退到场地前后缘外 0.25 —— 扇形的
    // 近端会自然溢出屏幕底边，只在场地前/后缘压一条窄边，不再横跨场地。
    const handY = 0.10;
    handFanSelf = HandFanComponent(
      codes: const [],
      worldPerDesignPx: handWpp,
      selfSide: true,
      layFlat: true,
    );
    handFanSelf.onCardTap = (seq, code) => onHandCardTap?.call(seq, code);
    // 平铺：**绕 X 轴** -90 度（euler 的第二参是 pitch=绕 X），卡面朝上。
    // 注意别写成 euler(-pi/2, 0, 0)——那是绕 Y 轴转，卡面会侧对相机、直接
    // 看不见。
    handFanSelf.rotation = NotifyingQuaternion.euler(0, -math.pi / 2, 0);
    handFanSelf.position = Vector3(0, handY, Field3DLayout.fieldD / 2 + 0.45);
    handFanOpp = HandFanComponent(
      codes: const [],
      worldPerDesignPx: handWpp,
      selfSide: false,
      layFlat: true,
    );
    // 回调用闭包而不是直接赋值：页面在 `onLoad` 之后才设置
    // `onHandCardTap` / `onOpponentHandTap`，闭包保证读到的永远是最新值。
    handFanOpp.onCardTap = (seq, code) => onOpponentHandTap?.call(seq, code);
    handFanOpp.rotation = NotifyingQuaternion.euler(0, -math.pi / 2, 0);
    handFanOpp.position = Vector3(0, handY, -Field3DLayout.fieldD / 2 - 0.45);
    // ── 导轨 / 名牌：世界锚定 ──────────────────────────────────
    // 世界锚定 + **与场地共面**：面板平铺在地面上，跟随场地一起透视，
    // 相机环绕时会像地砖一样产生位移/形变（贴相机则永远正面朝屏）。
    // 尺寸用世界尺度换算：1 设计 px = 4.17mm → 导轨 1.50×1.96 世界单位。
    // 细长条：设计宽 360 → 150（世界 0.63 宽 × 1.96 深，比例约 1:3.1），
    // 贴图按 150 宽重新排版，字形不被横向压扁。
    const railDisplayW = 150.0;
    const railWpp = 0.00417;
    const railW = railDisplayW * railWpp;
    // 与场地**共面**：平铺在地面上，左缘离场地右边界 x=fieldW/2 只留
    // 0.05，y 抬 12mm 避免与地砖 z-fighting。
    phaseRail = PhaseRailComponent(
      turn: 1,
      phase: DuelPhase.dp,
      displayWidth: railDisplayW,
      worldPerDesignPx: railWpp,
      // z 从场地中线挪到我方半场（+1.2），不再横在中间偏后。
      position: Vector3(
        Field3DLayout.fieldW / 2 + 0.05 + railW / 2,
        0.012,
        1.2,
      ),
    );
    // 两块名牌：世界尺寸 1.35×0.24（1 设计 px = 7.1mm），同样平铺在地面
    // （y=12mm），整块落在额外卡组区外侧边界之外：
    // - 对方：右缘对齐场地右边界 x=+3.5，贴在场地后缘 z=-2.5 之外；
    // - 我方：左缘对齐场地左边界 x=-3.5，贴在场地前缘 z=+2.5 之外。
    const plateWpp = 0.0071;
    const plateW = PlayerStatusSpec.plateW * plateWpp;
    const plateH = PlayerStatusSpec.plateH * plateWpp;
    oppPlate = PlayerStatusComponent(
      label: _oppLabel,
      accent: PlayerStatusSpec.oppAccent,
      worldPerDesignPx: plateWpp,
      position: Vector3(
        Field3DLayout.fieldW / 2 - plateW / 2,
        0.012,
        -Field3DLayout.fieldD / 2 - plateH / 2,
      ),
    );
    selfPlate = PlayerStatusComponent(
      label: _selfLabel,
      accent: PlayerStatusSpec.selfAccent,
      worldPerDesignPx: plateWpp,
      position: Vector3(
        -Field3DLayout.fieldW / 2 + plateW / 2,
        0.012,
        Field3DLayout.fieldD / 2 + plateH / 2,
      ),
    );
    // 离场落地：设计稿 `03 动效时间轴` 第 02/04 行的落点表现。
    // 送墓是「清白闪亮」，回卡组是「卡组顶下压 280ms」；
    // 回额外只收束变暗，不需要落点特效。
    zoneGrid.onExitLanded = (exit, ground) {
      switch (exit) {
        case CardExit.grave:
          effects.playGraveLanding(ground);
        case CardExit.deck:
          effects.playDeckTopPulse(ground);
        case CardExit.extra:
          break;
      }
    };
    await world.addAll([
      ArenaComponent(),
      zoneGrid,
      effects,
      // 世界锚定的面板：导轨立在场地右缘、名牌立在额外卡组区的外侧边界。
      // （它们在世界里，相机环绕时会露出透视；贴屏的只有手牌。）
      phaseRail,
      oppPlate,
      selfPlate,
      // 相机调试组件：罗盘按开关显示，环视能力始终在。
      cameraDebug = CameraDebugControl(
        camera: camera,
        showAxes: enableCameraDebug,
      ),
      // 两块手牌扇形（世界锚定，立在场地前后缘外）。
      handFanOpp,
      handFanSelf,
      // LP 变动数字：锚在各自名牌上方（谁掉血就弹在谁那边）。
      lpToast = LpToastComponent(
        camera: camera,
        selfAnchor: Vector3(
          selfPlate.position.x,
          selfPlate.position.y + 0.45,
          selfPlate.position.z,
        ),
        oppAnchor: Vector3(
          oppPlate.position.x,
          oppPlate.position.y + 0.45,
          oppPlate.position.z,
        ),
        selfPlayer: myController,
      ),
      // 飞牌：任意跨区移动（回手/上场）都有一段弧线，不再瞬移。
      cardMoveFlight = CardMoveFlightComponent(camera: camera),
      // 战斗信息牌：每次攻击各弹一次，播完自摘。
      battlePanel = BattlePanelComponent(camera: camera),
      // 中央倒计时：钉在场地中线上。
      centerTimer = CenterTimerComponent(
        // 两块 EMZ（x=±1, z=0）的中点，抬高 2cm 避免与地砖 z-fighting。
        position: Vector3(0, 0.03, 0),
      ),
      // 赛博双色侧光：品红（近端）+ 亮青（远端）。flame_3d 无平行光/IBL，
      // 点光按 1/d² 衰减；颜色刻意保留较高白度，避免卡图被染得太偏色。
      LightComponent.ambient(color: const Color(0xFF8E9AD6), intensity: 0.54),
      LightComponent.point(
        position: Vector3(3.2, 6, 4),
        color: const Color(0xFFFF6FB0),
        intensity: 58,
      ),
      LightComponent.point(
        position: Vector3(-3.2, 4.5, -5),
        color: const Color(0xFF6BE9FF),
        intensity: 42,
      ),
    ]);
    // HUD 子组件：顺序 = 渲染顺序（后加的画在上面）。
    // 手牌最上层（要能被点到），导轨其次，名牌最底。
    // 先开闸：下面 setTimer 会碰 late 字段
    //（onGameResize 可能早于装配跑过，靠 _sceneReady 挡住）。
    _sceneReady = true;
    // 装配前到达的倒计时文案补上。
    setTimer(_pendingTimer, mine: _pendingTimerMine);
    // 装配完立刻按场地投影摆一次。
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
  }

  /// Flutter 热重载：场景是 onLoad 一次性装配的 3D 组件树，热重载不会
  /// 回放 onLoad——所有 Canvas 程序化烘焙的贴图都会停在旧纹理上。
  ///
  /// 处理顺序：
  /// 1. 先让**全局**烘焙缓存失效（卡背/素材薄片/数字字形没挂在组件树上，
  ///    组件自身的 onHotReload 碰不到它们）；
  /// 2. 再让组件树自己处理：HUD 面板标脏重烘焙、场地/氛围重画、
  ///    立牌重新取纹理（见各组件覆写的 [Component.onHotReload]）；
  /// 3. 最后按当前视口重算 fov 与 HUD 摆位（常量/公式可能被改了）。
  @override
  void onHotReload() {
    CardTextureCache.instance.invalidateBaked();
    DigitAtlas.instance.invalidate();
    // 卡面角标（连锁 CLn / 红点）也是 Canvas 烘焙的进程内缓存。
    CardBadges.invalidate();
    super.onHotReload();
    unawaited(DigitAtlas.instance.ensureBaked());
    if (!_sceneReady) return;
    _applyFraming(size);
  }

  @override
  void update(double dt) {
    _followCardMenu();
    super.update(dt);
    if (!_sceneReady) return;
    cameraRig.tick(camera, dt);
    effects.cameraPosition = camera.position;
    // 相机每帧都在动（开场运镜 / 攻击震屏），HUD 要一直贴着场地，
    // 所以这里必须逐帧重算——不是只在 resize 时算一次。
  }

  /// 屏幕点击（逻辑像素）→ 射线拾取：手牌 → 立牌 → 地砖，由近及远。
  /// 场景未就绪（onLoad 未完成）时直接丢弃，避免触碰未初始化的
  /// late 字段（zoneGrid 等）。
  /// 手牌第 [index] 张的卡心 → 屏幕逻辑像素（左上角原点）。
  ///
  /// 手牌菜单要锚在卡上而不是点击点上：手牌扇形会因为张数变化整体重排，
  /// 菜单只有跟着卡心走，才在重排后仍然指着同一张卡。
  /// 返回 null 表示这张卡在相机背后或在扇形里越界。
  Vector2? handCardScreenCenter(int index, Size viewportSize) {
    final local = handFanSelf.cardCenter(index);
    if (local == null) return null;
    // 扇形组件本身只有位移（卡片自带朝向），世界坐标 = 扇形位置 + 卡局部位置。
    final world = handFanSelf.position + local;
    return worldToScreen(
      worldPoint: world,
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
  }

  void handleTap(Offset screenPoint, Size viewportSize) {
    if (!_sceneReady) return;
    final ray = screenPointToRay(
      screenPoint: Vector2(screenPoint.dx, screenPoint.dy),
      viewportSize: Vector2(viewportSize.width, viewportSize.height),
      viewMatrix: camera.viewMatrix,
      projectionMatrix: camera.projectionMatrix,
    );
    // 优先级：手牌（举在最前的 UI）→ 立牌（立体卡体）→ 地砖平面。
    //
    // 手牌在 HUD 平面上（相机前方 2.2），射线一定先撞到它，所以必须最先
    // 判定——否则点在手上会被底下的地砖抢走。
    //
    // 三处都用 `tapAt`：组件内部先拾取再派发，这里只拿「点到谁」用于调试
    // 文案，不再自己算几何（几何在 [CardComponent] 里，只此一份）。
    final handIndex = handFanSelf.tapAt(ray);
    if (handIndex != null) {
      lastTapResult = 'hand:$handIndex';
      return;
    }
    // 对方手牌：只画卡背，但点击同样要能弹检查器。
    final oppIndex = handFanOpp.tapAt(ray);
    if (oppIndex != null) {
      lastTapResult = 'opp-hand:$oppIndex';
      return;
    }
    // 回合导轨：平铺在场地右缘，和手牌一样是 UI 层，先于立牌判定。
    if (canTapPhase) {
      final phaseIndex = phaseRail.hitTest(ray);
      if (phaseIndex != null) {
        lastTapResult = 'rail:' + phaseIndex.toString();
        onPhaseTap?.call(phaseIndex);
        return;
      }
    }
    final cardKey = zoneGrid.tapAt(ray);
    if (cardKey != null) {
      lastTapResult = 'card:$cardKey';
      return;
    }
    // 地砖平面求交（y=0）→ 找最近的槽位。
    final t = intersectPlaneY(ray, 0);
    if (t == null) return;
    final hit = ray.at(t);
    ZoneSlot3D? best;
    var bestDist = double.infinity;
    for (final slot in slots) {
      final dx = (hit.x - slot.center.x).abs();
      final dz = (hit.z - slot.center.z).abs();
      const halfW = Field3DLayout.cellW / 2 + 0.02;
      const halfD = Field3DLayout.cellD / 2 + 0.02;
      if (dx <= halfW && dz <= halfD) {
        final d = dx + dz;
        if (d < bestDist) {
          bestDist = d;
          best = slot;
        }
      }
    }
    if (best != null) {
      lastTapResult = 'slot:' + best.id;
      onSlotTap?.call(best.id);
    } else {
      lastTapResult = 'none';
    }
  }
}
