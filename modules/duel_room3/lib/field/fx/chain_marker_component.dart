import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/components.dart';
import 'package:flame_3d/core.dart';
import 'package:flame_3d/resources.dart';

import '../../theme/cyber_skin.dart';
import '../util/tween_3d.dart';
import 'digit_atlas.dart';

/// 连锁顺序标记：场地中央上方的 CL-1 / CL-2 … 徽标。
///
/// 对应设计稿 `03 动效时间轴` 第 06 行：`MSG_CHAINING 70` / `MSG_CHAINED 71`
/// 触发，`chainIndex` 换序号，`SOLVING 72` / `END 74` 之后的 `CHAIN_END`
/// 复位应答权。**240 ms 弹出**是这一行唯一给死的数值。
///
/// 这一行是全时间轴里**唯一没有视觉稿**的一行，所以视觉上不复刻任何画面，
/// 而是复用场景已有的表现语言：
/// - 字形 = [DigitAtlas] 烘焙的白色 w900 贴图（与 `playDamageNumber` 同源）
/// - 底板 = 半透明深色 `PlaneMesh`（与 HUD 面板同色系）
/// - 弹入 = `easeOutBack` scale 0.01 → 1（与数字弹入同一缓动）
/// - 朝向 = billboard 跟随相机（与 `EffectsManager` 的数字 / 粒子同一算法）
///
/// 变换约定（与 `playDamageNumber` 一致）：
/// - 根组件位于 [anchor]（世界坐标），每个子平面在**局部坐标系**里平铺：
///   局部 +X = 屏幕右，局部 −Z = 屏幕上，局部 +Y = 朝相机
///   （根旋转为 `euler(yaw, π/2 + pitch, 0)`，把平躺平面立起并转向相机）
/// - 弹出只改根组件的 scale（子组件随继承一起缩放）
///
/// 生命周期：`show()` 可重复调用（复用同一徽标，换序号重弹一次），
/// `hide()` 缩回后自行 `removeFromParent()`；补间引擎由组件自带，
/// 不依赖 `EffectsManager.tweens`。
class ChainMarkerComponent extends Component3D {
  ChainMarkerComponent({required this.camera, required Vector3 anchor}) {
    position.setFrom(anchor);
  }

  /// 弹出时长（设计稿 `03 动效时间轴` 第 06 行：**240 ms**）。
  static const double popDuration = 0.24;

  /// 收尾（`CHAIN_END`）缩回时长。
  ///
  /// 设计稿未给收尾时长；取 160 ms，与 `playImpactFx` 的闪光同量级，
  /// 保证「弹得快、收得也快」，不拖住下一次连锁。
  static const double dismissDuration = 0.16;

  /// 单个字形平面尺寸。
  ///
  /// 卡宽是世界单位 0.66（[Field3DLayout.cardW]）。徽标是**角标**不是
  /// 主体，`CL1` 三个字位必须明显窄于一张卡，否则会盖住相邻卡槽
  /// （CL1/CL2 在相邻怪兽区时尤其明显）。
  static const double _glyphW = 0.17;
  static const double _glyphH = 0.235;

  /// 字形步进（略小于字宽，读起来更紧凑）。
  static const double _glyphGap = 0.115;

  /// 底板高度 / 左右留白（底板略大于字面）。
  static const double _plateH = 0.31;
  static const double _platePadX = 0.075;

  /// 字面相对底板的朝相机偏移，避免 z-fighting。
  static const double _glyphLift = 0.012;

  /// 字位上限：`CL` + 两位序号（连锁上限 99）。
  static const int _maxSlots = 4;

  /// 底板色：近黑深蓝，略带透明。
  static const ui.Color _plateColor = ui.Color(0xCC0A1220);

  final CameraComponent3D camera;
  final TweenEngine3D _tweens = TweenEngine3D();

  MeshComponent? _plate;
  final List<MeshComponent> _glyphSlots = [];
  final List<UnlitMaterial> _glyphMaterials = [];

  bool _built = false;
  bool _showing = false;
  int _chainIndex = 0;
  bool _pendingShow = false;

  /// 动画令牌：每次 show / hide 自增，旧补间的 apply / onComplete 立刻失效
  /// （[TweenEngine3D] 只支持整体 clear，没有单条取消）。
  int _animToken = 0;

  /// 是否正在显示。
  bool get isShowing => _showing;

  /// 当前连锁序号（1 起；未显示时为 0）。
  int get chainIndex => _chainIndex;

  ui.Color get _accent =>
      CyberSkin.isOn ? CyberPalette.cyan : CyberPalette.classicCyan;

  @override
  Future<void> onLoad() async {
    // 字形贴图由 [DigitAtlas] 统一烘焙，与伤害数字共用（幂等）。
    await DigitAtlas.instance.ensureBaked();
    _build();
    if (_pendingShow) {
      _pendingShow = false;
      _layoutText('CL$_chainIndex');
      _playPop();
    }
  }

  /// 弹出第 [index] 个连锁（1 起）。
  ///
  /// 已显示时复用同一个徽标：只换序号并重新弹一次，不叠加第二个徽标。
  void show(int index) {
    final next = index < 1 ? 1 : index;
    _chainIndex = next;
    _showing = true;
    if (!_built) {
      // onLoad 还在烘焙字形：挂载完成后接着播，避免出现空徽标。
      _pendingShow = true;
      return;
    }
    _layoutText('CL$next');
    _playPop();
  }

  /// 收链（CHAIN_END）：缩回并隐藏。
  void hide() {
    final token = ++_animToken;
    _tweens.clear();
    _pendingShow = false;
    if (!_showing || !_built) {
      // 还没弹过就收：直接摘牌，不留一个缩到 0 的隐形组件。
      _showing = false;
      if (isMounted) removeFromParent();
      return;
    }
    _tweens.addScalar(
      ScalarTween(
        from: scale.x,
        to: 0.01,
        duration: dismissDuration,
        ease: easeOutCubic,
        apply: (v) {
          if (token != _animToken) return;
          scale.setFrom(Vector3.all(v));
        },
        onComplete: () {
          if (token != _animToken) return;
          _showing = false;
          removeFromParent();
        },
      ),
    );
  }

  /// 240 ms `easeOutBack` 弹出（scale 0.01 → 1.0）。
  void _playPop() {
    final token = ++_animToken;
    _tweens.clear();
    scale.setFrom(Vector3.all(0.01));
    _tweens.addScalar(
      ScalarTween(
        from: 0.01,
        to: 1.0,
        duration: popDuration,
        ease: easeOutBack,
        apply: (v) {
          if (token != _animToken) return;
          scale.setFrom(Vector3.all(v));
        },
      ),
    );
  }

  /// 建底板 + 固定字位（[_maxSlots] 个），之后只换贴图与位置，不再增删组件。
  void _build() {
    final plate = MeshComponent(
      mesh: PlaneMesh(
        size: Vector2(1, _plateH),
        material: UnlitMaterial(albedoColor: _plateColor),
      ),
      scale: Vector3.zero(),
    );
    add(plate);
    _plate = plate;

    for (var i = 0; i < _maxSlots; i++) {
      final material = UnlitMaterial(albedoColor: _accent);
      final slot = MeshComponent(
        mesh: PlaneMesh(size: Vector2(_glyphW, _glyphH), material: material),
        scale: Vector3.zero(),
      );
      add(slot);
      _glyphSlots.add(slot);
      _glyphMaterials.add(material);
    }
    // 未 show() 前整体缩到不可见，挂在场上也不会有可见像素。
    scale.setFrom(Vector3.all(0.01));
    _built = true;
  }

  /// 把 [text] 逐字符铺到字位上（与 `playDamageNumber` 同一手法：
  /// 每个字符取一张 [DigitAtlas] 贴图，不做多位数拆位以外的特殊排版）。
  void _layoutText(String text) {
    final chars = text.split('');
    final count = math.min(chars.length, _maxSlots);
    // 水平居中：第一个字的左偏 = -(count-1)/2 个步进。
    final left = -(count - 1) / 2;
    for (var i = 0; i < _maxSlots; i++) {
      final slot = _glyphSlots[i];
      if (i >= count) {
        slot.scale.setFrom(Vector3.zero());
        continue;
      }
      final texture = DigitAtlas.instance.glyph(chars[i]);
      final material = _glyphMaterials[i];
      if (texture != null) material.albedoTexture = texture;
      material.albedoColor = _accent;
      slot
        ..scale.setFrom(Vector3.all(1))
        ..position.setFrom(Vector3((left + i) * _glyphGap, _glyphLift, 0));
    }
    _plate?.scale.setFrom(Vector3(count * _glyphGap + _platePadX, 1, 1));
  }

  @override
  void update(double dt) {
    _tweens.tick(dt);
    // billboard：法线指向相机（与 EffectsManager 的数字 / 粒子同一算法）
    final toCam = camera.position - position;
    final dist = toCam.length;
    if (dist <= 1e-4) return;
    final yaw = math.atan2(toCam.x, toCam.z);
    final pitch = -math.asin((toCam.y / dist).clamp(-1.0, 1.0));
    rotation.setFrom(Quaternion.euler(yaw, 1.5707963 + pitch, 0));
  }

  @override
  void onRemove() {
    _tweens.clear();
    super.onRemove();
  }
}
