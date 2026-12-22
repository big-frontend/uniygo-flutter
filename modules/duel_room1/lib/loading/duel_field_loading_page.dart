import 'dart:async';
import '../theme/celestial_art.dart';
import '../widgets/arena.dart';

import 'package:flutter/material.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// ④ 决斗场地加载页。
///
/// room1 没有 room3 的 3D 入场资源，使用独立的轻量加载页隔离阶段切换，
/// 避免等候/猜拳组件与 Flame 场地同时挂载。
class DuelFieldLoadingPage extends StatefulWidget {
  const DuelFieldLoadingPage({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<DuelFieldLoadingPage> createState() => _DuelFieldLoadingPageState();
}

class _DuelFieldLoadingPageState extends State<DuelFieldLoadingPage> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 700), widget.onFinished);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Arena(
    child: TweenAnimationBuilder<double>(
      tween: Tween(
        begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0,
        end: 1,
      ),
      duration: const Duration(milliseconds: 620),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 820,
          height: 320,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final right in [false, true])
                Positioned(
                  left: right ? null : 80 * t,
                  right: right ? 80 * t : null,
                  child: CustomPaint(
                    size: const Size.square(230),
                    painter: DragonCrest(
                      right ? DuelTheme.rose : DuelTheme.aqua,
                      flip: right,
                    ),
                  ),
                ),
              Transform.scale(
                scale: 1.28 - .28 * t,
                child: Text(
                  'DUEL',
                  style: DuelTheme.display.copyWith(
                    fontSize: 55,
                    fontStyle: FontStyle.italic,
                    color: DuelTheme.gold,
                    shadows: const [
                      Shadow(color: DuelTheme.brass, blurRadius: 24),
                    ],
                  ),
                ),
              ),
              const Positioned(
                bottom: 15,
                child: Text(
                  '正在载入决斗场地…',
                  style: TextStyle(
                    color: DuelTheme.textBody,
                    fontSize: 16,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
