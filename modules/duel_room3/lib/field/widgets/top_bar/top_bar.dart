import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duel_room3/field/widgets/menus/hud_action.dart';
import 'package:duel_room3/theme/hud_theme.dart';
import 'package:flutter/material.dart';

/// 设计稿里的四个装饰图标（调用方没注入动作时用它占位）。
const List<IconData> _decorIcons = [
  Icons.menu,
  Icons.grid_view,
  Icons.hexagon_outlined,
  Icons.fullscreen,
];

/// 场地页顶部工具栏：比分徽标 + 右上一排方块按钮。
///
/// 合并自原 [TopBar] 与 [TopBar]：两者同处顶栏、
/// 共用同一条 `s = 屏高 / 900` 缩放基准，拆成两个文件只会让定位代码分散。
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.s,
    required this.actions,
    this.room,
    this.showMatchScore = false,
  });

  final double s;
  final List<HudAction> actions;

  /// 传入且 [showMatchScore] 为真时，在顶栏左侧画比分徽标。
  final DuelRoomState? room;
  final bool showMatchScore;

  static const double _boxSize = 34;
  static const double _boxGap = 8;
  static const double _iconSize = 17;

  static const Color _fill = Color(0xFF183D62);
  static const Color _edge = Color(0xFF22E6FF);
  static const Color _idleIcon = Color(0xFF8FB3C4);

  ButtonStyle _style(double s, Color? iconColor) => IconButton.styleFrom(
    fixedSize: Size.square(_boxSize * s),
    minimumSize: Size.square(_boxSize * s),
    maximumSize: Size.square(_boxSize * s),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    backgroundColor: _fill,
    foregroundColor: iconColor ?? _idleIcon,
    disabledBackgroundColor: _fill,
    disabledForegroundColor: _idleIcon,
    side: BorderSide(color: _edge.withValues(alpha: 0.22), width: 1 * s),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8 * s)),
    overlayColor: _edge.withValues(alpha: 0.12),
  );

  Widget _button({
    required IconData icon,
    required double s,
    String? tooltip,
    Color? color,
    VoidCallback? onTap,
  }) => IconButton(
    onPressed: onTap,
    tooltip: tooltip,
    icon: Icon(icon, size: _iconSize * s),
    style: _style(s, color),
  );

  Widget _buildActions() => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      if (actions.isEmpty)
        for (final icon in _decorIcons)
          Padding(
            padding: EdgeInsets.only(left: _boxGap * s),
            child: _button(icon: icon, s: s),
          )
      else
        for (final action in actions)
          Padding(
            padding: EdgeInsets.only(left: _boxGap * s),
            child: _button(
              icon: action.icon,
              tooltip: action.tooltip,
              color: action.color,
              onTap: action.onTap,
              s: s,
            ),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final room = this.room;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showMatchScore && room != null) ...[
          MatchScoreBadge(room: room, scale: s),
          SizedBox(width: _boxGap * s),
        ],
        _buildActions(),
      ],
    );
  }
}

/// 场地页顶部的 match 比分徽标：`1 : 0` + 局号。
///
/// 刻意做得小且半透明：场地页的信息主体是牌面与 LP，比分只是「这场打到
/// 第几局、谁领先」的参考。领先方用金色，落后方用次级灰。
class MatchScoreBadge extends StatelessWidget {
  const MatchScoreBadge({required this.room, required this.scale});

  final DuelRoomState room;

  /// `s = 屏高 / 900`：比分徽章的尺寸/字号全部按设计 px 给，乘它落屏。
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final myLead = room.myMatchWins > room.opponentMatchWins;
    final oppLead = room.opponentMatchWins > room.myMatchWins;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 5 * s),
      decoration: HudTheme.panel(radius: 16 * s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${room.myMatchWins}',
            style: TextStyle(
              color: myLead ? HudTheme.gold : HudTheme.textSecondary,
              fontSize: 15 * s,
              fontWeight: FontWeight.w800,
              fontFamily: 'JetBrains Mono',
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8 * s),
            child: Text(
              ':',
              style: HudTheme.caption.copyWith(
                fontSize: 11 * s,
                color: HudTheme.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${room.opponentMatchWins}',
            style: TextStyle(
              color: oppLead ? HudTheme.gold : HudTheme.textSecondary,
              fontSize: 15 * s,
              fontWeight: FontWeight.w800,
              fontFamily: 'JetBrains Mono',
            ),
          ),
          SizedBox(width: 10 * s),
          Container(
            width: (1 * s).clamp(0.5, 1.0),
            height: 12 * s,
            color: HudTheme.panelBorder,
          ),
          SizedBox(width: 10 * s),
          Text(
            '第 ${room.matchGameNumber} 局',
            style: HudTheme.caption.copyWith(
              fontSize: 11 * s,
              color: HudTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
