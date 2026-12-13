import 'dart:ui';

import 'package:biz/duel/states/duel_menu.dart';
import 'package:biz/duel/states/action_menu_state.dart';

/// 「卡片菜单」请求：由 3D 场景发起，交给 Flutter overlay 渲染。
///
/// 为什么不直接用 showMenu / MenuAnchor：
/// 1. 两者都是 popover，位置在打开那一刻定死；手牌扇形重排（张数变化）后
///    菜单会和卡片脱节，而这些菜单又必须跟着卡走；
/// 2. popover 依赖 Overlay/Navigator，和 flame 的 GameWidget 抢手势的历史
///    问题容易复现「点了没菜单」。
///
/// 改成 flame 的 overlay（Duel3DGame.cardMenu + 页面注册的 builder）：
/// 菜单就是普通 Flutter widget，浮在画布之上；锚点由 3D 侧每帧重投影，
/// 想跟着卡片动只需要更新 anchor。
class CardMenuRequest {
  const CardMenuRequest({
    required this.title,
    required this.entries,
    required this.anchor,
    this.cardBottom,
    this.handIndex,
  });

  /// 菜单标题（卡名 · 区域），作为不可点的一行显示。
  final String title;

  final List<ActionMenuEntry> entries;

  /// 锚点（屏幕逻辑像素，左上角原点）= 卡片**顶边中点**。手牌菜单每帧重投影。
  final Offset anchor;

  /// 卡片**底边**的屏幕 y。上方放不下菜单时，菜单从底边往下展开（不会
  /// 压在卡面上）。未知时退回 [anchor] 下方。
  final double? cardBottom;

  /// 若来自手牌：手牌下标。非空时 3D 侧每帧跟随该卡的投影位置。
  final int? handIndex;

  CardMenuRequest copyWith({Offset? anchor, double? cardBottom}) =>
      CardMenuRequest(
        title: title,
        entries: entries,
        anchor: anchor ?? this.anchor,
        cardBottom: cardBottom ?? this.cardBottom,
        handIndex: handIndex,
      );
}
