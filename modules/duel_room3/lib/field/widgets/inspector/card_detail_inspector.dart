import 'package:flutter/material.dart';
import 'package:resource_data/card_info.dart' as pkg;

import '../card/card_widget.dart';
import '../../../theme/hud_theme.dart';

/// MDPro3 风格卡片详情抽屉：贴左缘停靠，大图 + 类型/属性/种族/等级 +
/// 攻守 + 可滚动效果文本 + 卡号。
///
/// 为什么做成「抽屉」而不是居中浮动卡片：3D 场景里居中面板会压住半个场地，
/// 点卡时既看不清场地也看不清卡；贴边停靠后场地仍然可读。面板高度由父级
/// Positioned(top/bottom) 决定，屏幕变矮时**效果文本内部滚动**，整块不溢出。
class CardDetailInspector extends StatelessWidget {
  const CardDetailInspector({
    super.key,
    required this.code,
    required this.info,
    required this.onClose,
  });

  final int? code;
  final pkg.CardInfo? info;
  final VoidCallback onClose;

  /// 抽屉宽度：卡图 168 + 左右内边距 12×2 + 描边。
  static const double drawerWidth = 208;

  @override
  Widget build(BuildContext context) {
    final c = code;
    if (c == null || c <= 0) return const SizedBox.shrink();
    final card = info;
    return SizedBox(
      width: drawerWidth,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: HudTheme.glowPanel(radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('卡片详情', style: HudTheme.caption),
                const Spacer(),
                InkWell(
                  onTap: onClose,
                  borderRadius: BorderRadius.circular(12),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(
                      Icons.close,
                      size: 15,
                      color: HudTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // 整块内容滚动：矮屏（手机横屏只剩 170dp）时卡图 + 攻守 +
            // 效果文本的总高度一定超过面板，只让效果文本滚动仍会溢出。
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      card?.name ?? ('Card #$c'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: HudTheme.title.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: CardWidget(code: c, width: 168, height: 245),
                    ),
                    const SizedBox(height: 8),
                    if (card != null) ...[
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          _Chip(text: card.kindLabel),
                          if (card.isMonster) _Chip(text: card.attributeText),
                          if (card.isMonster && !card.isLink)
                            _Chip(text: card.raceText),
                          if (card.isMonster) _Chip(text: _rankText(card)),
                          if (card.isPendulum)
                            _Chip(
                              text: '${card.lscale}/${card.rscale}',
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (card.isMonster)
                        Text(_attackText(card), style: _statStyle),
                      const SizedBox(height: 6),
                      Text(
                        card.desc,
                        style: HudTheme.caption.copyWith(
                          color: HudTheme.textPrimary,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      '#$c',
                      style: HudTheme.caption.copyWith(
                        color: HudTheme.textSecondary,
                        fontSize: 9,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static TextStyle get _statStyle =>
      HudTheme.body.copyWith(color: HudTheme.gold, fontSize: 12);

  /// 攻守：负值是「?」（未知数值的怪兽），连接怪兽没有守备力。
  static String _attackText(pkg.CardInfo card) {
    final atk = card.attack < 0 ? '?' : '${card.attack}';
    if (card.isLink) return 'ATK $atk';
    final def = card.defense < 0 ? '?' : '${card.defense}';
    return 'ATK $atk / DEF $def';
  }

  /// 等级：超量写 RANK、连接写 LINK、灵摆写 LV，其余写星——只写数字会看不懂。
  static String _rankText(pkg.CardInfo card) {
    final lv = card.level;
    if (card.isLink) return 'LINK $lv';
    if (card.isXyz) return 'RANK $lv';
    if (card.isPendulum) return 'LV $lv';
    return '★ $lv';
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: HudTheme.cyanDim,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: HudTheme.caption.copyWith(
          color: HudTheme.cyan,
          fontSize: 9,
          height: 1.2,
        ),
      ),
    );
  }
}
