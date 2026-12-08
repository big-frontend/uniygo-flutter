/// HUD 的尺寸 / 缩放 / 计时三件套（纯逻辑，可单测）。
///
/// 原来散在几个文件里：models/hud_canvas.dart（画布尺寸）、
/// util/hud_scale.dart（设计 px → 逻辑 px）、util/duel_timer.dart（计时）。
/// 其中原来的 util/hud_space.dart 已经没有生产代码在用（世界换算现在由
/// Field3DLayout.designPxPerUnit 承担），随本次整理删除。
/// 它们描述的是同一件事——「设计稿的 1600×900 怎么落到屏幕和 3D 里」——
/// 所以合成一个文件，避免到处 import 四个。
library;

import 'package:biz/duel/room/duel_room_state.dart';
import 'package:flutter/widgets.dart';


// ───────────────────────── 画布尺寸 ─────────────────────────

/// 设计稿主视觉画布尺寸（F00 / F14 都是 1600×900）。
///
/// 页面上所有 HUD 常量都按这张画布给（单位「设计 px」），运行期只乘一个
/// 缩放系数 s = 屏高 / 900 换成逻辑像素。宽度方向不做等比缩放：
/// 比 1600 宽的画幅多出来的部分交给「贴边 / 居中」两套锚点各自消化。
const double kHudDesignWidth = 1600;
const double kHudDesignHeight = 900;

// ───────────────────────── 设计 px → 逻辑 px ─────────────────────────

/// 唯一的缩放来源：s = 屏高 / 900。
///
/// 实机横屏（2400×1080、dpr 2.75、左侧 96 物理 px 刘海）落地是 838×377dp，
/// s ≈ 0.42。任何一处漏乘都会比 HUD 大一圈，实机上肉眼立刻能看出来。
double hudScaleOf(BuildContext context) =>
    MediaQuery.sizeOf(context).height / kHudDesignHeight;

/// 顶部居中浮层（等待提示 / 先后攻提示 / 选择窗口提示）的纵向位置。
///
/// 比分徽章已并入右上 [TopBar]，不再占用居中行，因此这里只保留一行。
const double kHudTopRow = 110;

/// 对手等待条（MSG_WAITING）的顶部位置：设计稿 688:1 为 y=118。
///
/// 比常规顶部行低 8 设计 px，刚好落在对方手牌扇形下沿之外。
const double kHudOppWaitTop = 118;

// ───────────────────────── 计时格式化 ─────────────────────────

/// 右上 TURN 04 / BP / 02:14 的计时段。
///
/// seconds <= 0 表示该房间不计时（协议下发 0），显示 --:--；
/// 否则补零成 mm:ss。超过 99 分钟就让分钟位自然变长——决斗不会打到
/// 那么久，但截断会比显示得难看更糟。
String formatDuelTimer(int seconds) {
  if (seconds <= 0) return '--:--';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
