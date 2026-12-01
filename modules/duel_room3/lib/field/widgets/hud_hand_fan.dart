import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/hand_fan_spec.dart';
import 'hud_card_fan.dart';

// ───────────────────────── 底部手牌扇形 ─────────────────────────

/// 设计稿里的己方手牌扇形（`C/HandFan/Front`，6 张 / 36° / 7.2°）。
///
/// 正式对局用 `HandBar`（可点、带选中态），这里是**纯展示**版本：
/// 只有卡背线框 + 倒数第 3 张的酸绿高亮，用来对齐设计稿主视图。
///
/// 几何全部来自 [HandFanSpec]；卡按**卡心**定位再绕卡心旋转，
/// 这样 AABB 扩张和设计稿实测值自然对齐。
class HudHandFan extends StatelessWidget {
  const HudHandFan({super.key, required this.s, required this.count});

  final double s;
  final int count;

  /// 设计稿实测：普通卡描边 (24,160,184)、高亮卡 (136,176,72)。
  static const Color _edge = Color(0xFF18A0B8);
  static const Color _highlight = Color(0xFF88B048);
  static const Color _body = Color(0xFF0F324A);
  static const Color _band = Color(0xFF123E58);

  @override
  Widget build(BuildContext context) {
    final n = count <= 0 ? 1 : count;
    final half = (n - 1) / 2;
    // 设计稿高亮的正是「倒数第 3 张」。
    final highlight = n >= 3 ? n - 3 : -1;
    return SizedBox(
      width: (HandFanSpec.cardW + n * HandFanSpec.centerGap) * s,
      height: HandFanSpec.boxH * s,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < n; i++) _cardAt(i, half, i == highlight),
        ],
      ),
    );
  }

  Widget _cardAt(int i, double half, bool highlighted) {
    final k = half == 0 ? 0.0 : (i - half) / half;
    final cx = HandFanSpec.cardW / 2 + (i - half) * HandFanSpec.centerGap;
    // 盒顶 = 中心卡顶，所以中心卡的卡心 y 就是卡高的一半。
    final cy = HandFanSpec.cardH / 2 + HandFanSpec.edgeDrop * k * k;
    return Positioned(
      left: (cx - HandFanSpec.cardW / 2) * s,
      top: (cy - HandFanSpec.cardH / 2) * s,
      child: Transform.rotate(
        angle: HandFanSpec.stepAngle * k * math.pi / 180,
        child: HudCardShell(
          s: s,
          width: HandFanSpec.cardW,
          height: HandFanSpec.cardH,
          // 高亮卡**只换描边**，卡面与普通卡一致。
          color: highlighted ? _highlight : _edge,
          filled: true,
          bodyColor: _body,
          bandColor: _band,
          showDiamond: false,
        ),
      ),
    );
  }
}
