import 'dart:ui' as ui;

import 'package:flame_3d/camera.dart';
import 'package:flame_3d/core.dart';

import 'player_status_spec.dart';
import '../../util/tween_3d.dart';
import '../ground_panel_component.dart';
import 'player_status_painter.dart';

/// 3D 名牌：设计稿左上的品红牌（对方）/ 左下的青牌（我方）。
///
/// 两块牌**同一套受光**（都是左缘亮），早期「我方名牌右上受光」的设定
/// 在新版设计稿里已经没有了。
///
/// 牌面内容是 `名字 · LP 8000 · HAND 5 · DECK 31`，数据由调用方按帧喂
/// 进来；只有内容真的变化时才重烘焙纹理（LP 每回合都在变，但一帧里不会）。
class PlayerStatusComponent extends GroundPanelComponent {
  PlayerStatusComponent({
    required String label,
    required ui.Color accent,
    super.position,
    required super.worldPerDesignPx,
    double scale = 1.0,
  }) : _painter = PlayerStatusPainter(
         label: label,
         accent: accent,
         width: PlayerStatusSpec.plateW * scale,
         height: PlayerStatusSpec.plateH * scale,
         fontSize: PlayerStatusSpec.plateFontSize * scale,
       ),
       super(
         designWidth: PlayerStatusSpec.plateW * scale,
         designHeight: PlayerStatusSpec.plateH * scale,
         // 名牌上有等宽小字：2 倍烘焙保清晰，放大版再乘上 scale。
         pixelRatio: 2 * scale,
       );

  /// 面向相机（billboard）。
  ///
  /// 名牌本来是躺在场地两端地面上的：俯视机位下**远端那块**几乎是侧着看
  /// 的，文字被压成一条、根本读不出来（「对方 LP 看不清」的根因）。这里取
  /// 相机基把牌面摆成与屏幕平行——近端那块本来接近平行，姿态几乎不变，
  /// 远端那块会自动立起来，两边都可读。
  void faceCamera(CameraComponent3D camera) {
    final forward = camera.forward;
    if (forward.length2 < 1e-8) return;
    forward.normalize();
    final right = camera.right;
    if (right.length2 < 1e-8) return;
    right.normalize();
    final screenUp = right.cross(forward)..normalize();
    final normal = -forward;
    final down = -screenUp;
    // flame_3d 的 Matrix3/Quaternion 按列读取基向量：
    // 第 0 列 right、第 1 列 normal、第 2 列 down。
    final basis = Matrix3.identity()
      ..setEntry(0, 0, right.x)
      ..setEntry(1, 0, right.y)
      ..setEntry(2, 0, right.z)
      ..setEntry(0, 1, normal.x)
      ..setEntry(1, 1, normal.y)
      ..setEntry(2, 1, normal.z)
      ..setEntry(0, 2, down.x)
      ..setEntry(1, 2, down.y)
      ..setEntry(2, 2, down.z);
    rotation.setFrom(Quaternion.fromRotation(basis));
  }

  final PlayerStatusPainter _painter;

  /// 闪烁补间（掉血/回血时整块染色一次）。
  final TweenEngine3D _fx = TweenEngine3D();

  /// 闪烁时长：短促但不至于看不见。
  static const Duration flashDuration = Duration(milliseconds: 520);

  /// 伤害 / 回复的闪烁色。
  static const ui.Color damageFlash = ui.Color(0xFFFF4B6E);
  static const ui.Color healFlash = ui.Color(0xFF7CFF9B);

  /// 整块闪一次：伤害红、回复绿。
  ///
  /// 只乘材质色、不重烘焙，所以是逐帧动画；结束回到白色（原色）。
  void flash({required bool heal}) {
    final target = heal ? healFlash : damageFlash;
    _fx.clear();
    _fx.addScalar(
      ScalarTween(
        from: 0,
        to: 1,
        duration: (flashDuration.inMilliseconds / 1000),
        apply: (t) {
          // 0 → 1 → 0 的脉冲，峰值在前半段。
          final k = t < 0.45 ? t / 0.45 : (1 - t) / 0.55;
          tint = ui.Color.lerp(
            const ui.Color(0xFFFFFFFF),
            target,
            k.clamp(0.0, 1.0),
          )!;
        },
        onComplete: () => tint = const ui.Color(0xFFFFFFFF),
      ),
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    _fx.tick(dt);
  }

  /// 牌面文字。
  String get label => _painter.label;

  /// 更新牌面（内容不变则跳过重烘焙）。
  set label(String value) {
    if (value == _painter.label) return;
    _painter.label = value;
    markDirty();
  }

  /// 描边 / 文字颜色（对方品红、我方青）。
  ui.Color get accent => _painter.accent;

  set accent(ui.Color value) {
    if (value == _painter.accent) return;
    _painter.accent = value;
    markDirty();
  }

  @override
  void paintComponent(ui.Canvas canvas, ui.Size size) => _painter.paint(canvas);
}
