import 'package:flutter/material.dart';

import 'stage_controller.dart';
import '../themes/stage_style.dart';
import '../widgets/stage_card_scroller.dart';

class StageRoster extends StatelessWidget {
  const StageRoster({super.key, required this.controller});
  final StageController controller;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 98,
    child: StageCardScroller(
      key: const ValueKey('cardlive-roster-scroll'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      itemCount: controller.actors.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final actor = controller.actors[index];
        final selected = controller.selectedId == actor.id;
        return SizedBox(
          width: 224,
          child: Material(
            color: selected ? const Color(0xFF303529) : StageStyle.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected
                    ? StageStyle.gold.withValues(alpha: 0.55)
                    : StageStyle.line,
              ),
            ),
            child: InkWell(
              onTap: () => controller.focus(actor.id),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 32,
                      color: actor.monster.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${actor.id.toString().padLeft(2, '0')}  ${actor.monster.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: StageStyle.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (actor.status == StageActorStatus.failed)
                            InkWell(
                              key: ValueKey('cardlive-retry-${actor.id}'),
                              onTap: () => controller.retry(actor.id),
                              child: const Text(
                                '加载失败 · 点击重试',
                                style: TextStyle(
                                  color: Color(0xFFFFAC93),
                                  fontSize: 10,
                                ),
                              ),
                            )
                          else
                            Text(
                              actor.status == StageActorStatus.loading
                                  ? '正在登台…'
                                  : selected
                                  ? '舞台焦点'
                                  : '舞台成员',
                              style: const TextStyle(
                                color: StageStyle.muted,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey('cardlive-remove-${actor.id}'),
                      tooltip: '退场',
                      onPressed: () => controller.remove(actor.id),
                      icon: const Icon(
                        Icons.close,
                        color: StageStyle.muted,
                        size: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
