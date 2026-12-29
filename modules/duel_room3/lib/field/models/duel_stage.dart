import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'table_projection.dart';
import 'field_layout.dart';

/// 与 R1 同档的安全区设计基准。只改变边缘界面密度，世界单位不随档位变化。
enum DuelProfile {
  phone(Size(844, 390), 1),
  tablet(Size(1180, 820), 1.28),
  desktop(Size(1920, 1080), 1.65);

  const DuelProfile(this.base, this.controls);
  final Size base;
  final double controls;

  static DuelProfile forSize(Size size) => size.height < 540 || size.width < 960
      ? phone
      : size.width < 1440
      ? tablet
      : desktop;
}

/// 坐标原点为窗口左上角，相机和输入只看 world。
@immutable
class DuelStage {
  factory DuelStage.resolve(Size size, {bool panelOpen = false}) {
    final profile = DuelProfile.forSize(size);
    final fit = math.min(
      size.width / profile.base.width,
      size.height / profile.base.height,
    );
    final density = fit * profile.controls;
    final panel = math.min(size.width, math.max(266.0, 266 * density));
    const canDock = false;
    final play = Offset.zero & size;
    return DuelStage._(size, profile, fit, play, panel, canDock);
  }

  const DuelStage._(
    this.size,
    this.profile,
    this.fit,
    this.play,
    this.panelWidth,
    this.canDock,
  );
  final Size size;
  final DuelProfile profile;
  final double fit;
  final Rect play;
  final double panelWidth;
  final bool canDock;

  // 统一横向构图，4:3 平板按宽度取景，超宽窗口沿水平方向延伸。
  Rect get world => Rect.fromCenter(
    center: play.center + Offset(0, play.height * .025),
    width: play.width,
    height: math.min(play.height * .94, play.width / 1.70),
  );

  double get density => profile.controls * fit;
  double get gap => 10 * density;
  double get controlScale => math.max(1, density);
  // 屏幕工具栏独立于场地投影，按三套基准控制视觉密度。
  double get toolsScale =>
      fit *
      switch (profile) {
        DuelProfile.phone => .82,
        DuelProfile.tablet => 1.10,
        DuelProfile.desktop => 1.65,
      };
  double get panelScale => math.max(1, density * .85);
  bool get compactTools => play.width < 600 * controlScale;
  bool get autoLog => canDock && size.width - panelWidth >= 1.85 * size.height;

  Rect life(bool self) {
    final baseWidth = switch (profile) {
      DuelProfile.phone => 108.0,
      DuelProfile.tablet => 184.0,
      DuelProfile.desktop => 264.0,
    };
    final width = math.min(world.width * .19, baseWidth * fit);
    final height = width / 3;
    final slot = Field3DLayout.buildSlots(
      0,
    ).firstWhere((slot) => slot.label == (self ? 'self_extra' : 'opp_extra'));
    final projection = TableProjection.plane(world.size, .025);
    final corners = [
      for (final x in [-Field3DLayout.cardW / 2, Field3DLayout.cardW / 2])
        for (final z in [-Field3DLayout.cardH / 2, Field3DLayout.cardH / 2])
          world.center +
              MatrixUtils.transformPoint(
                projection,
                Offset(slot.center.x + x, slot.center.z + z) *
                    TableProjection.unit,
              ),
    ];
    final left = corners.map((p) => p.dx).reduce(math.min);
    final right = corners.map((p) => p.dx).reduce(math.max);
    final top = corners.map((p) => p.dy).reduce(math.min);
    final bottom = corners.map((p) => p.dy).reduce(math.max);
    // 与 R1 一致：LP 位于额外卡组外侧，共享投影后的卡面边界。
    final x = self ? left - width : right;
    final y = self
        ? math.max(bottom, world.center.dy + world.height * .36) +
              4 * controlScale
        : top - height - 4 * controlScale;
    return Rect.fromLTWH(
      x.clamp(gap, play.right - width - gap),
      y.clamp(gap, play.bottom - height - gap),
      width,
      height,
    );
  }

  Rect get tools => Rect.fromLTWH(
    play.right - 176 * toolsScale - gap,
    gap,
    176 * toolsScale,
    44 * toolsScale,
  );
  Rect get communication => Rect.fromLTWH(
    rail.right + gap,
    rail.bottom - 88 * controlScale,
    44 * controlScale,
    88 * controlScale,
  );

  // 回合轨道与沟通组沿我方牌桌右缘底对齐，单位为桌面世界坐标。
  static const railOrigin = Offset(3.32, -.05);
  static const communicationOrigin = Offset(3.97, 1.51);

  Rect inlineCommands(double handHeight) {
    // 手机收窄提示框，保持按钮至少 44 逻辑像素高。
    final scale = profile == DuelProfile.phone ? 1.0 : controlScale;
    final width = math.min(
      play.width - 2 * gap,
      (profile == DuelProfile.phone ? 204 : 260) * scale,
    );
    final height = 78 * scale;
    final bottom =
        play.bottom -
        handHeight * .78 -
        18 * math.min(size.width / 844, size.height / 390);
    return Rect.fromLTWH(
      play.center.dx - width / 2,
      bottom - height,
      width,
      height,
    );
  }

  Rect get commands {
    final w = math.min(play.width * .251, 230 * controlScale);
    final h = math.min(78 * controlScale, world.height * .196);
    return Rect.fromLTWH(play.right - gap - w, play.bottom - gap - h, w, h);
  }

  Rect get rail {
    final top = world.top + world.height * .16;
    final height = math.min(
      world.height * .40,
      math.max(0.0, commands.top - top - gap),
    );
    final width = math.min(height * .28, play.width * .094);
    return Rect.fromLTWH(
      world.right - world.width * .13 - width,
      (top + commands.top - gap - height) / 2,
      width,
      height,
    );
  }

  Rect get response {
    final w = 44 * controlScale;
    return Rect.fromLTWH(
      world.left + world.width * .08,
      math.min(world.center.dy, play.bottom - 132 * controlScale),
      w,
      132 * controlScale,
    );
  }

  // 在缩放前的抽屉坐标中限制卡图高度，横屏为效果正文预留空间。
  double get detailImageWidth =>
      math.min(172, detail.height / panelScale * .36 * 59 / 86);

  Rect get detail => Rect.fromLTWH(
    0,
    0,
    math.min(play.width * .48, math.max(206.0, 225 * density)),
    play.height,
  );

  Rect drawer(double keyboard) => Rect.fromLTWH(
    size.width - panelWidth,
    0,
    panelWidth,
    (size.height - keyboard).clamp(math.min(size.height, 96.0), size.height),
  );
}

/// 设计尺寸与点击坐标一起等比变换。子树在局部约束下排版和滚动。
class StageLayer extends StatelessWidget {
  const StageLayer({
    super.key,
    required this.rect,
    required this.scale,
    required this.child,
  });
  final Rect rect;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => rect.isEmpty || scale <= 0
      ? const SizedBox.shrink()
      : Positioned.fromRect(
          rect: rect,
          child: FittedBox(
            child: SizedBox.fromSize(size: rect.size / scale, child: child),
          ),
        );
}

/// 与牌桌共用 XZ 世界平面及相机投影，Flutter 自动反算透视后的指针坐标。
class WorldStageLayer extends StatelessWidget {
  const WorldStageLayer({
    super.key,
    required this.world,
    required this.position,
    required this.worldSize,
    required this.designSize,
    required this.child,
  });
  final Rect world;
  final Offset position;
  final Size worldSize, designSize;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final matrix = TableProjection.plane(world.size, .025)
      ..translateByDouble(
        position.dx * TableProjection.unit,
        position.dy * TableProjection.unit,
        0,
        1,
      )
      ..scaleByDouble(
        worldSize.width * TableProjection.unit / designSize.width,
        worldSize.height * TableProjection.unit / designSize.height,
        1,
        1,
      );
    return Positioned.fromRect(
      rect: world,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: world.width / 2,
            top: world.height / 2,
            width: designSize.width,
            height: designSize.height,
            child: Transform(
              transform: matrix,
              transformHitTests: true,
              child: SizedBox.fromSize(size: designSize, child: child),
            ),
          ),
        ],
      ),
    );
  }
}
