import 'package:biz/duel/states/duel_log_state.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:flutter/material.dart';
import 'tools_theme.dart';

class DuelLogDrawer extends StatefulWidget {
  const DuelLogDrawer({
    super.key,
    required this.entries,
    required this.myController,
    required this.duelist,
  });
  final List<DuelLogEntry> entries;
  final bool duelist;
  final int myController;

  @override
  State<DuelLogDrawer> createState() => _DuelLogDrawerState();
}

class _DuelLogDrawerState extends State<DuelLogDrawer> {
  int? side;
  @override
  Widget build(BuildContext context) {
    final entries = widget.entries
        .where(
          (e) =>
              side == null ||
              e.player == side ||
              e.action == DuelAction.turn ||
              e.action == DuelAction.phase,
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Row(
            children: [
              for (final (id, label) in <(int?, String)>[
                (null, '全部'),
                (
                  widget.myController,
                  widget.duelist ? '我方' : 'P${widget.myController + 1}',
                ),
                (
                  1 - widget.myController,
                  widget.duelist ? '对方' : 'P${2 - widget.myController}',
                ),
              ])
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => side = id),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      alignment: Alignment.center,
                      height: 34,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                        color: side == id
                            ? ToolsTheme.gold
                            : ToolsTheme.panelHigh,
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: side == id
                              ? Colors.black
                              : ToolsTheme.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('等待决斗操作'))
              : ListView.builder(
                  key: ValueKey(side),
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: entries.length,
                  itemBuilder: (context, i) {
                    final e = entries[entries.length - 1 - i];
                    return _EventRow(
                      entry: e,
                      self: e.player == widget.myController,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.entry, required this.self});
  final DuelLogEntry entry;
  final bool self;
  @override
  Widget build(BuildContext context) {
    final e = entry;
    final tint = e.player == null
        ? ToolsTheme.gold
        : self
        ? ToolsTheme.aqua
        : ToolsTheme.rose;
    final (icon, label) = switch (e.action) {
      DuelAction.draw => (Icons.library_add_outlined, '抽卡'),
      DuelAction.attack => (Icons.flash_on_rounded, '攻击'),
      DuelAction.summon => (Icons.auto_awesome, '召唤'),
      DuelAction.chain => (Icons.link, '连锁'),
      DuelAction.move => (Icons.swap_horiz, '移动'),
      DuelAction.setCard => (Icons.layers_outlined, '盖放'),
      DuelAction.lp => (Icons.favorite, 'LP'),
      DuelAction.turn => (Icons.flag, '回合'),
      DuelAction.phase => (Icons.double_arrow, '阶段'),
      DuelAction.info => (Icons.circle_outlined, '记录'),
    };
    if (e.action == DuelAction.turn) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [tint.withValues(alpha: .22), Colors.transparent],
          ),
          border: Border(left: BorderSide(color: tint, width: 3)),
        ),
        child: Row(
          children: [
            Text(
              'TURN  ${e.turn}',
              style: ToolsTheme.caption.copyWith(color: tint, letterSpacing: 1),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${e.name ?? ""} 的回合',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ToolsTheme.ivory,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (e.action == DuelAction.phase) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                e.text,
                style: const TextStyle(color: ToolsTheme.gold, fontSize: 12),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
      );
    }
    final code = e.code ?? 0;
    return Stack(
      children: [
        Positioned(
          left: 15,
          top: 0,
          bottom: 0,
          child: Container(width: 1, color: ToolsTheme.panelBorder),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Container(
                width: 31,
                height: 31,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ToolsTheme.panelHigh,
                  border: Border.all(color: tint.withValues(alpha: .5)),
                ),
                child: Icon(icon, size: 16, color: tint),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: LinearGradient(
                      colors: [
                        tint.withValues(alpha: .10),
                        ToolsTheme.panelHigh,
                      ],
                    ),
                  ),
                  child: Row(
                    children: [
                      if (code > 0)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: InkWell(
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (context) => Dialog(
                                backgroundColor: Colors.transparent,
                                child: GestureDetector(
                                  onTap: () => Navigator.pop(context),
                                  child: CardImage(
                                    code: code,
                                    width: 320,
                                    height: 464,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: CardImage(
                                key: ValueKey(code),
                                code: code,
                                width: 43,
                                height: 62,
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    e.name ?? '系统',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tint,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Text(
                                  e.amount == null
                                      ? label
                                      : 'LP ${e.amount! > 0 ? "+" : ""}${e.amount}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: e.amount == null
                                        ? ToolsTheme.textSecondary
                                        : e.amount! > 0
                                        ? Colors.greenAccent
                                        : ToolsTheme.rose,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              e.text,
                              style: const TextStyle(
                                color: ToolsTheme.ivory,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
