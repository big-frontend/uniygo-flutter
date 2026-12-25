import 'dart:math' as math;

import 'package:flutter/widgets.dart';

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

/// 坐标原点在 SafeArea 内。背景在此区域外单独 cover；相机和输入只看 world。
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
    final canDock =
        size.width >= 1200 && size.width - panel >= 1.36 * size.height;
    final reserve = panelOpen && canDock ? panel : 0.0;
    final play = Rect.fromLTWH(0, 0, size.width - reserve, size.height);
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
    center: play.center,
    width: play.width,
    height: math.min(play.height, play.width / 1.70),
  );

  double get density => profile.controls * fit;
  double get gap => 10 * density;
  double get controlScale => math.max(1, density);
  double get panelScale => math.max(1, density * .85);
  bool get compactTools => play.width < 600 * controlScale;
  bool get autoLog => canDock && size.width - panelWidth >= 1.85 * size.height;

  Rect life(bool self) {
    final width = math.min(play.width * .285, 192 * density);
    final height = width / 3;
    return Rect.fromLTWH(
      world.left + world.width * .11,
      self ? world.bottom - gap - height : world.top + gap,
      width,
      height,
    );
  }

  Rect get tools => Rect.fromLTWH(
    world.right - world.width * .06 - 220 * controlScale,
    world.top + gap,
    220 * controlScale,
    44 * controlScale,
  );

  Rect get commands {
    final w = math.min(play.width * .251, 230 * controlScale);
    final h = math.min(78 * controlScale, world.height * .196);
    return Rect.fromLTWH(play.right - gap - w, play.bottom - gap - h, w, h);
  }

  Rect get rail {
    final top = world.top + world.height * .16;
    final height = math.min(
      world.height * .56,
      math.max(0.0, commands.top - top - gap),
    );
    final width = math.min(height * .28, play.width * .094);
    return Rect.fromLTWH(
      world.right - world.width * .07 - width,
      (top + commands.top - gap - height) / 2,
      width,
      height,
    );
  }

  Rect get response {
    final w = math.min(116 * controlScale, play.width * .146);
    return Rect.fromLTWH(gap, play.center.dy - w * .29, w, w * .58);
  }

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
