import 'dart:ui' as ui;

import '../../theme/hud_theme.dart';
import 'ground_panel_component.dart';

/// 场地中央的回合倒计时：**平铺在两块额外怪兽区正中间**（世界原点）。
///
/// 平铺：平面躺在 XZ、法线 +Y，贴图上边指向 -Z（与卡槽短码同一朝向），
/// 从默认机位看文字是正的。
///
/// 为什么平铺而不是立一块朝向相机的广告牌：
/// - 「在两个 EMZ 之间居中」是**场地位置**要求。平铺在 (0,0,0) 后它天然
///   落在两块 EMZ 的对称中心、也处在 EMZ 这一行的行带中间；广告牌浮在
///   行带上沿，投影出来只有横向居中、纵向偏上；
/// - 平铺后不再和立牌/手牌抢深度排序，也不会随相机俯仰漂移。
class CenterTimerComponent extends GroundPanelComponent {
  CenterTimerComponent({super.position})
    : super(
        // 220×64 设计 px × 0.005 = 1.1×0.32 世界单位：两块 EMZ 之间净空
        // 1.38，两侧各留 0.14。
        designWidth: 220,
        designHeight: 64,
        worldPerDesignPx: 0.005,
        pixelRatio: 3,
      );

  /// 文案（mm:ss）；空串时画占位。
  String label = '';

  /// 是否轮到己方（决定配色）。
  bool mine = true;

  /// 更新倒计时文案（内容没变不重烘焙）。
  void setLabel(String value) {
    if (value == label) return;
    label = value;
    markDirty();
  }

  void setMine(bool value) {
    if (value == mine) return;
    mine = value;
    markDirty();
  }

  @override
  void paintComponent(ui.Canvas canvas, ui.Size size) {
    final w = size.width;
    final h = size.height;
    final accent = mine ? HudTheme.cyan : HudTheme.danger;
    final painter =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: ui.TextAlign.center,
              fontSize: 46,
              fontWeight: ui.FontWeight.w700,
              fontFamily: 'monospace',
              maxLines: 1,
            ),
          )
          ..pushStyle(ui.TextStyle(color: accent, letterSpacing: 1))
          ..addText(label.isEmpty ? '--:--' : label);
    final paragraph = painter.build()
      ..layout(ui.ParagraphConstraints(width: w));
    canvas.drawParagraph(paragraph, ui.Offset(0, (h - paragraph.height) / 2));
  }
}
