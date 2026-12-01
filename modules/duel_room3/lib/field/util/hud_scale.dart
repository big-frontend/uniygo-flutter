import 'package:biz/duel/room/duel_room_state.dart';
import 'package:flutter/widgets.dart';

import '../models/hud_canvas.dart';

// 画布尺寸的唯一来源是 `models/hud_canvas.dart`；这里转出去，让只关心
// 缩放的调用方（浮层、动作条）不必再多 import 一个模型文件。
export '../models/hud_canvas.dart' show kHudDesignHeight;

/// 唯一的缩放来源：`s = 屏高 / 900`。
///
/// 实机横屏（2400×1080、dpr 2.75、左侧 96 物理 px 刘海）落地是 838×377dp，
/// `s ≈ 0.42`。任何一处漏乘都会比 HUD 大一圈，实机上肉眼立刻能看出来。
double hudScaleOf(BuildContext context) =>
    MediaQuery.sizeOf(context).height / kHudDesignHeight;

/// 顶部居中浮层的第一行（设计 px）。
///
/// 对方卡背扇形从 12 占到 102，居中元素必须让到它下面；等待提示、先后攻
/// 提示、选择窗口提示都排这一行（三者互斥，同一时刻只会有一个）。
const double kHudTopRow = 110;

/// 顶部居中浮层的第二行：BO3 比分徽章占着第一行时，其余元素整体降一格。
const double kHudTopRowWithScore = 140;

/// 是否显示 BO3 比分：观战者不计分，第 1 局（0:0）也不显示。
///
/// 比分徽章的位置和「别的浮层要不要让位」必须用同一个判断，否则两处
/// 各写一遍必然漂移（曾经比分显示时等待提示压在比分上）。
bool hudShowsMatchScore(DuelRoomState room) =>
    room.selfType.isDuelist && room.matchGamesPlayed > 0;

/// 顶部居中浮层当前该落在哪一行。
double hudTopRowOf(DuelRoomState room) =>
    hudShowsMatchScore(room) ? kHudTopRowWithScore : kHudTopRow;
