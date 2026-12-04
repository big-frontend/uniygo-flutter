import 'package:flutter/material.dart';

import '../models/hud_action.dart';
import '../models/hand_fan_spec.dart';
import '../models/hud_canvas.dart';
import '../models/hud_phase.dart';
import '../models/phase_rail_geometry.dart';
import 'hud_atmosphere.dart';
import 'hud_card_fan.dart';
import 'hud_hand_fan.dart';
import 'hud_phase_rail.dart';
import 'hud_plate.dart';
import 'hud_top_right_bar.dart';

/// 设计画布尺寸：所有常量都按 1600×900 给，运行时整体等比缩放。
const double _dw = kHudDesignWidth;
const double _dh = kHudDesignHeight;

/// 设计稿 F00 的 HUD 层（屏幕空间，不参与 3D 投影）。
///
/// 整套尺寸来自对 `f00.png`（1600×900）的像素测量，缩放系数
/// `s = 屏幕高 / 900`：手机上高度是硬约束，宽度方向多出来的部分让
/// 左右两组元素各自贴边（设计稿里它们就是贴边的）。
///
/// 五块主体（**只有这五块是游戏内 UI**）：
/// - 左上：名牌 300×32（品红描边）
/// - 右上：`TURN 04 / BP / 02:14` + 4 个 30×30 图标按钮
/// - 右侧：TURN 阶段导轨（251..695，梯形，BP 段高亮）
/// - 顶部：对方手牌卡背 5 张 / 73×90 / 展开 30°
/// - 底部：我方手牌 6 张 / 85×133 / 展开 30° / 第 4 张酸绿高亮
///
/// 设计稿上还有一堆 `//` 形式的设计说明（左侧五行「我方魔陷区 1-5」、
/// `FIELD GRID //` 规格行、`Z-ORDER` 图例、`HAND 6 //` 事件流、
/// `TAP 1 → 检查器` 提示），那是交付文档，不是游戏 UI，这里不实现。
class DuelHudLayer extends StatelessWidget {
  const DuelHudLayer({
    super.key,
    this.playerName = 'NEON_RIVAL',
    this.lp = 5600,
    this.hand = 5,
    this.deck = 32,
    this.turn = 4,
    this.turnSide = '对方回合',
    this.phase = HudPhase.battle,
    this.timer = '02:14',
    this.opponentHand = 5,
    this.selfHand = 6,
    this.selfName = '混沌龙博士',
    this.selfLp = 8000,
    this.selfDeck = 31,
    this.topRightActions = const [],
    this.showAtmosphere = true,
    this.showSelfHand = true,
    this.showPhaseRail = true,
  });

  final String playerName;
  final int lp;
  final int hand;
  final int deck;
  final int turn;
  final String turnSide;
  final HudPhase phase;
  final String timer;
  final int opponentHand;
  final int selfHand;
  final String selfName;
  final int selfLp;
  final int selfDeck;

  /// 右上角按钮。非空时**替换**设计稿的四个装饰图标（正式对局用）。
  final List<HudAction> topRightActions;

  /// 左上的品红/青蓝辉光。正式页要它（3D 场景底色是均匀的暗板）。
  final bool showAtmosphere;

  /// 底部我方手牌扇形。正式页用自己的 `HandBar`（可点、带选中态），
  /// 这里关掉避免两套手牌叠在一起。
  final bool showSelfHand;

  /// 右侧阶段导轨。正式页用自己的 `PhaseRail`（带阶段动作回包），
  /// 这里关掉；设计稿的梯形装饰不会跟着显示。
  final bool showPhaseRail;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final s = h / _dh;
        if (h <= 0 || constraints.maxWidth <= 0) {
          return const SizedBox.shrink();
        }
        // 贴右边距（设计稿坐标 → 屏幕）：宽屏多出来的部分不会把右栏拉走。
        double r(double designX) => (_dw - designX) * s;

        return IgnorePointer(
          child: Stack(
            children: [
              // ── 底层：设计稿的背景光晕（左上品红 / 右上青蓝 / 顶部蓝雾）──
              if (showAtmosphere) const Positioned.fill(child: HudAtmosphere()),

              // ── 左上：名牌 ──
              // 设计稿 `588:387` 300×38 @ (24,16)，左缘叠一条 3px 竖条 `588:388`。
              Positioned(
                left: 24 * s,
                top: 16 * s,
                child: HudPlate(
                  s: s,
                  width: 300,
                  height: 38,
                  // 设计稿实测描边与文字同为 (187,48,121)，比原 (255,60,124) 暗一档。
                  color: const Color(0xFFBB3079),
                  text: '$playerName  ·  LP $lp  ·  HAND $hand  ·  DECK $deck',
                  fontSize: 10,
                ),
              ),

              // ── 顶部：对方卡背扇形 ──
              // 设计稿 `597:4462`：实例盒 286×108 @ (657,0)，盒心正好是
              // 画布中心 x=800。盒内 y=0 就到顶了（最外侧卡从 0.2 起）。
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: HudCardFan.boxH * s,
                child: Center(
                  child: HudCardFan(s: s, count: opponentHand),
                ),
              ),

              // ── 右上：回合 / 阶段 / 计时 + 图标 ──
              // 设计稿 `588:8312` 160×34 @ (1430,14)：四个 34×34 方块，
              // 节距 42（间距 8），最右一颗右缘落在 x=1590。
              Positioned(
                right: r(1590),
                top: 14 * s,
                child: HudTopRightBar(
                  s: s,
                  turn: turn,
                  phase: phase,
                  timer: timer,
                  actions: topRightActions,
                ),
              ),

              // ── 右侧：阶段导轨 ──
              // 设计稿 `597:4461` 是一个 360×470 的实例 @ (1236,254)：
              // 盒内 x 33.6..328 / y 0..446 才是梯形面板，右侧 32px 与
              // 底部 24px 留给 3D 厚度（右侧暗壁 + 底部投影）。
              if (showPhaseRail)
                Positioned(
                  key: const Key('hud-phase-rail'),
                  // 实例盒落在设计稿 x 1236..1596。
                  right: r(1236 + PhaseRailGeometry.boxW),
                  top: 254 * s,
                  width: PhaseRailGeometry.boxW * s,
                  height: PhaseRailGeometry.boxH * s,
                  child: HudPhaseRail(
                    s: s,
                    turn: turn,
                    turnSide: turnSide,
                    phase: phase,
                  ),
                ),

              // ── 底部：我方手牌扇形 ──
              // 设计稿最低点 y≈886（画布 900），所以留 14 设计 px；
              // `left/right: 0` 会把宽度拉满，必须 Center 才能让扇形居中。
              if (showSelfHand)
                Positioned(
                  key: const Key('hud-self-hand'),
                  left: 0,
                  right: 0,
                  bottom: HandFanSpec.bottomInset * s,
                  child: Center(
                    child: HudHandFan(s: s, count: selfHand),
                  ),
                ),

              // ── 底部：自身名牌（设计稿左下角那块青边状态条）──
              // 设计稿 `588:389` 300×34 @ (24,730) + 左缘 3px 竖条 `588:390`。
              Positioned(
                left: 24 * s,
                top: 730 * s,
                child: HudPlate(
                  s: s,
                  width: 300,
                  height: 34,
                  color: const Color(0xFF3FA8CC),
                  text:
                      '$selfName  ·  LP $selfLp  ·  HAND $selfHand  ·  DECK $selfDeck',
                  fontSize: 10,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
