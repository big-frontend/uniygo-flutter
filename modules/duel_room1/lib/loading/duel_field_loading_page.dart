import 'dart:async';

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
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF080E18),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: DuelTheme.accent,
            ),
          ),
          SizedBox(height: 14),
          Text(
            '正在载入决斗场地…',
            style: TextStyle(color: Color(0xFF8CA6C4), fontSize: 13),
          ),
        ],
      ),
    ),
  );
}
