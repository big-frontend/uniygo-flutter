import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../field/models/duel_stage.dart';
import '../field/widgets/arena_backdrop.dart';

/// 背景全屏覆盖，内容按完整窗口和同一设计基准缩放。小窗口由各页重新排版。
class DuelRoomBackdrop extends StatelessWidget {
  const DuelRoomBackdrop({super.key, this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ArenaBackdrop(),
      const RepaintBoundary(child: CustomPaint(painter: ArenaCompass())),
      DuelViewport(
        scaleControls: true,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    ],
  );
}

/// 手机、平板、桌面和浏览器始终沿用横向构图。缩到最小工作区后整体等比缩放。
/// 对局内的相机与控件分别定位，其余流程页用同一控件倍率。
class DuelViewport extends StatelessWidget {
  const DuelViewport({
    super.key,
    required this.child,
    this.scaleControls = false,
  });
  final Widget child;
  final bool scaleControls;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.biggest.isEmpty) return const SizedBox.shrink();
      final area = Size(
        box.maxWidth,
        math.min(box.maxHeight, box.maxWidth * .8),
      );
      final limit = math.min(area.width / 480, area.height / 270);
      final scale = math.min(
        limit,
        scaleControls ? DuelStage.resolve(area).controlScale : 1.0,
      );
      final logical = area / scale;
      final media = MediaQuery.of(context);
      final bottomInset = math.max(
        0.0,
        media.viewInsets.bottom - (box.maxHeight - area.height) / 2,
      );
      return FittedBox(
        child: SizedBox.fromSize(
          size: logical,
          child: MediaQuery(
            data: media.copyWith(
              size: logical,
              padding: EdgeInsets.zero,
              viewPadding: EdgeInsets.zero,
              systemGestureInsets: EdgeInsets.zero,
              viewInsets:
                  media.viewInsets.copyWith(bottom: bottomInset) / scale,
            ),
            child: child,
          ),
        ),
      );
    },
  );
}
