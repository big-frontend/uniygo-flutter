import 'dart:ui' as ui;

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
  }) : _painter = PlayerStatusPainter(
         label: label,
         accent: accent,
         width: PlayerStatusSpec.plateW,
         height: PlayerStatusSpec.plateH,
         fontSize: PlayerStatusSpec.plateFontSize,
       ),
       super(
         designWidth: PlayerStatusSpec.plateW,
         designHeight: PlayerStatusSpec.plateH,
         // 名牌上有等宽小字，2 倍烘焙保清晰。
         pixelRatio: 2,
         // 与场地共面：平铺在额外卡组区外侧的地面上。
       );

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