import 'package:flutter/material.dart';

import 'package:biz/duel/states/duel_menu.dart';
import '../card/card_widget.dart';
import '../../../theme/hud_theme.dart';
import '../../duel_field_page.dart';
import 'package:biz/duel/states/action_menu_state.dart';

/// 「可发动」的统一强调色。
///
/// 面板主体是青色系，「可发动」若也用青色就会被当成普通选中态；用琥珀金
/// 与之互补，一眼能从一片青里跳出来（与 room1 的 activatableGold 同值）。
const _activatableGold = Color(0xFFFFC400);

/// 区域浏览器（墓地 / 除外 / 额外卡组）：**非模态**停靠面板。
///
/// 与旧实现的区别：
/// - 旧版是「左半遮罩 + 右半面板」的全屏弹层，点空白处才能关，浏览时场地
///   完全被压住；现在贴右缘停靠，**遮罩不复存在**，面板外仍可点场地
///   （点别的牌堆直接切换浏览内容，overlay 换 key 天然支持）；
/// - 标题带座位名与张数，「可发动」张数做成金ambers色 chip 并**呼吸脉冲**；
/// - 选中卡用青色描边、可发动卡用金色脉冲环 + 角标，两种状态互不混淆；
/// - 列表为空但该区域有里侧卡（对手额外卡组）时，提示「里侧不可见」，
///   而不是笼统的「（空）」。
///
/// 本组件是纯展示组件：区域条目、动作菜单、可发动集合、选中态都由调用方
/// （fuel_field_page.dart 的 Consumer）从 provider 取好后注入；点卡/关闭动作
/// 反过来以回调交回页面执行。组件内不 import riverpod、不出现 ref/Consumer。
class MultiCardInspector extends StatefulWidget {
  const MultiCardInspector({
    super.key,
    required this.zoneKey,
    required this.entries,
    required this.actions,
    required this.activatableSequences,
    required this.selectedSequence,
    required this.recordedCount,
    required this.isDuelist,
    required this.onCardTap,
    required this.onClose,
  });

  /// 区域 key（self_grave / opp_removed / ...），标题文案与卡数回查用。
  final String zoneKey;

  /// 区域内可见的卡片条目（multiCardEntriesProvider(zoneKey)）。
  final List<MultiCardEntry> entries;

  /// 选中卡的操作条（multiCardActionsProvider(zoneKey)）。
  final List<ActionMenuEntry> actions;

  /// 当前窗口下可发动/可召唤的卡位（multiCardActivatableSequencesProvider）。
  final Set<int> activatableSequences;

  /// 面板内选中的卡位（inspectorProvider.selectedMultiCardSequence）。
  final int? selectedSequence;

  /// 该区域服务端记录的卡数（board.getZoneCodes(zoneKey).length）：
  /// 与可见条目数的差值即里侧不可见的卡。
  final int recordedCount;

  /// 是否决斗者：决定标题里的座位称谓（我们可以用「我方/对方」，
  /// 观战者改用 ENG-1 / ENG-2）。
  final bool isDuelist;

  /// 点卡 = 选中（驱动动作菜单）+ 检视；动作回包由页面侧分发。
  final void Function(MultiCardEntry entry) onCardTap;

  /// 关闭面板（inspectorProvider.closeMultiCardInspector）。
  final VoidCallback onClose;

  /// 面板宽度：4 列 78px 卡图刚好放得下。
  static const double panelWidth = 340;

  @override
  State<MultiCardInspector> createState() => _MultiCardInspectorState();
}

class _MultiCardInspectorState extends State<MultiCardInspector>
    with SingleTickerProviderStateMixin {
  /// 可发动卡的金色呼吸环：整个面板共用一个 controller，
  /// 没有可发动卡时停表归零（避免每帧重建所有 tile）。
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  void _syncGlow(bool hasActivatable) {
    if (hasActivatable) {
      if (!_glow.isAnimating) _glow.repeat(reverse: true);
    } else if (_glow.isAnimating) {
      _glow.stop();
      _glow.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zoneKey = widget.zoneKey;
    final entries = widget.entries;
    final actions = widget.actions;
    final activatable = widget.activatableSequences;
    _syncGlow(activatable.isNotEmpty);

    final title = _zoneTitle(zoneKey, isDuelist: widget.isDuelist);
    // 该区域服务端记录的卡数 vs 可见条目数：差值是里侧不可见的卡。
    final recorded = widget.recordedCount;
    final hidden = recorded > entries.length ? recorded - entries.length : 0;

    return SizedBox(
      width: MultiCardInspector.panelWidth,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: HudTheme.glowPanel(radius: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              title: title,
              count: entries.length + hidden,
              activatableCount: activatable.length,
              glow: _glow,
              onClose: widget.onClose,
            ),
            const Divider(color: HudTheme.panelBorder, height: 12),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        _emptyText(zoneKey, recorded: recorded, hidden: hidden),
                        textAlign: TextAlign.center,
                        style: HudTheme.caption,
                      ),
                    )
                  : GridView.builder(
                      padding: EdgeInsets.zero,
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 78,
                            childAspectRatio: 59 / 86,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return _CardTile(
                          entry: entry,
                          selected: widget.selectedSequence == entry.sequence,
                          activatable: activatable.contains(entry.sequence),
                          glow: _glow,
                          onTap: () => widget.onCardTap(entry),
                        );
                      },
                    ),
            ),
            if (entries.isNotEmpty && hidden > 0)
              Text(
                '另有 $hidden 张未公开卡片',
                textAlign: TextAlign.center,
                style: HudTheme.caption,
              ),
            if (actions.isNotEmpty) ...[
              const Divider(color: HudTheme.panelBorder, height: 12),
              _ActionRow(actions: actions, onDone: widget.onClose),
            ],
          ],
        ),
      ),
    );
  }

  /// 空态文案。
  ///
  /// 对手额外卡组是**协议层就看不到**的：服务端对「对方 EXTRA」只下发张数
  ///（见 docs/superpowers/specs/2026-12-01-duel-protocol-driven-ui-spec.md 的
  /// 权限条款），只有 MSG_CONFIRM_EXTRATOP 揭示时才带卡码。所以这里不能笼统
  /// 写「里侧不可见」——那会让人以为客户端漏渲染或点坏了。
  static String _emptyText(
    String zoneKey, {
    required int recorded,
    required int hidden,
  }) {
    if (zoneKey == 'opp_extra') {
      return recorded > 0 ? '对手额外卡组未公开\n服务端只下发张数（$recorded 张）' : '对手额外卡组为空';
    }
    if (hidden > 0) return '里侧不可见（共 $recorded 张）';
    return '（空）';
  }

  static String _zoneTitle(String zoneKey, {required bool isDuelist}) {
    final who = switch (zoneKey) {
      'self_grave' ||
      'self_removed' ||
      'self_extra' => seatLabel(0, isDuelist: isDuelist),
      'opp_grave' ||
      'opp_removed' ||
      'opp_extra' => seatLabel(1, isDuelist: isDuelist),
      _ => '',
    };
    final what = switch (zoneKey) {
      'self_grave' || 'opp_grave' => '墓地',
      'self_removed' || 'opp_removed' => '除外',
      'self_extra' || 'opp_extra' => '额外卡组',
      _ => zoneKey,
    };
    return who.isEmpty ? what : who + what;
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.count,
    required this.activatableCount,
    required this.glow,
    required this.onClose,
  });

  final String title;
  final int count;
  final int activatableCount;
  final Animation<double> glow;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: HudTheme.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 6),
        Text('($count)', style: HudTheme.caption),
        if (activatableCount > 0)
          AnimatedBuilder(
            animation: glow,
            builder: (context, child) => Opacity(
              // 0.45 → 1 呼吸，让「有可发动的卡」在余光里也能注意到。
              opacity: 0.45 + 0.55 * glow.value,
              child: child,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: _activatableGold,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                '可发动 $activatableCount',
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                ),
              ),
            ),
          ),
        IconButton(
          tooltip: '关闭卡堆',
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 18, color: HudTheme.textPrimary),
        ),
      ],
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.entry,
    required this.selected,
    required this.activatable,
    required this.glow,
    required this.onTap,
  });

  final MultiCardEntry entry;
  final bool selected;
  final bool activatable;
  final Animation<double> glow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 卡片本体交给 CardWidget：图片 / 选中描边 / 里侧卡背统一在这里。
        // 可发动用金色呼吸环（与青色选中态区分），环色靠 borderColor 传入。
        AnimatedBuilder(
          animation: glow,
          builder: (context, _) => CardWidget(
            code: entry.code,
            width: 78,
            selected: selected,
            radius: 4,
            borderColor: activatable
                ? _activatableGold.withValues(alpha: 0.45 + 0.55 * glow.value)
                : null,
            onTap: onTap,
          ),
        ),
        if (activatable)
          const Positioned(left: 2, top: 2, child: _GoldBadge(text: '可发动')),
      ],
    );
  }
}

class _GoldBadge extends StatelessWidget {
  const _GoldBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: _activatableGold,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 7,
          fontWeight: FontWeight.w900,
          height: 1.2,
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.actions, required this.onDone});

  final List<ActionMenuEntry> actions;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 6,
        children: [
          for (final action in actions)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: HudTheme.cyanDim,
                foregroundColor: HudTheme.cyan,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 11),
              ),
              onPressed: () {
                action.onTap();
                onDone();
              },
              child: Text(action.label),
            ),
        ],
      ),
    );
  }
}
