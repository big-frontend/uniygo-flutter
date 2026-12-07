import 'package:biz/duel/models/duel_menu.dart';
import 'package:flutter/material.dart';

import '../../../theme/hud_theme.dart';
import '../../duel_3d_game.dart';
import '../../models/card_menu_request.dart';

/// 卡片菜单浮层：注册为 flame overlay（game.cardMenuOverlay），
/// 由 Duel3DGame.cardMenu 驱动。
///
/// 用 flame overlay 而不是 showMenu / MenuAnchor：
/// - overlay 是普通 Flutter widget，浮在 GameWidget 之上，不参与 flame 的
///   手势竞技场，也不会和 GameWidget 的 opaque 命中测试抢事件；
/// - 位置完全由我们自己排（CardMenuRequest.anchor），3D 侧每帧重投影锚点
///   就能实现「菜单跟着卡走」（手牌扇形重排时不会脱节）。
class CardMenuOverlay extends StatelessWidget {
  const CardMenuOverlay({super.key, required this.game});

  final Duel3DGame game;

  /// 菜单宽度（逻辑像素）：够放「改变表示形式」这种 6 字按钮。
  static const double menuWidth = 176;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CardMenuRequest?>(
      valueListenable: game.cardMenu,
      builder: (context, request, _) {
        if (request == null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final maxX = constraints.maxWidth - menuWidth - 8;
            final maxY = constraints.maxHeight - 8;
            final left = request.anchor.dx.clamp(8.0, maxX < 8 ? 8.0 : maxX);
            final top = (request.anchor.dy - 12).clamp(8.0, maxY);
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: game.closeCardMenu,
                  ),
                ),
                Positioned(
                  left: left,
                  top: top,
                  width: menuWidth,
                  child: _MenuBody(game: game, request: request),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MenuBody extends StatelessWidget {
  const _MenuBody({required this.game, required this.request});

  final Duel3DGame game;
  final CardMenuRequest request;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: HudTheme.glowPanel(radius: 10),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
              child: Text(
                request.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: HudTheme.caption.copyWith(
                  color: HudTheme.cyan,
                  fontSize: 10,
                ),
              ),
            ),
            for (final entry in request.entries)
              _MenuRow(
                entry: entry,
                onTap: () {
                  game.closeCardMenu();
                  entry.onTap();
                },
              ),
            if (request.entries.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
                child: Text('无可用操作', style: HudTheme.caption),
              ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.entry, required this.onTap});

  final ActionMenuEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(
          entry.label,
          style: HudTheme.body.copyWith(
            color: HudTheme.textPrimary,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
