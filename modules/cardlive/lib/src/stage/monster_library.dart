import 'package:flutter/material.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_model/resource_model.dart';

import '../monster_catalog.dart';
import '../widgets/monster_card_preview.dart';
import 'stage_controller.dart';
import '../util/stage_add_action.dart';
import '../themes/stage_style.dart';
import '../widgets/stage_card_scroller.dart';

class MonsterLibrary extends StatelessWidget {
  const MonsterLibrary({
    super.key,
    required this.controller,
    this.horizontal = false,
  });
  final StageController controller;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: StageStyle.panel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, horizontal ? 10 : 24, 20, 12),
            child: Row(
              children: [
                const Icon(
                  Icons.style_outlined,
                  color: StageStyle.gold,
                  size: 18,
                ),
                const SizedBox(width: 10),
                const Text(
                  '怪兽卡库',
                  style: TextStyle(
                    color: StageStyle.text,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                Text(
                  '点卡预览',
                  style: TextStyle(color: StageStyle.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          if (!horizontal)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Text(
                '点卡片查看预览，点添加邀请登台。',
                style: TextStyle(
                  color: StageStyle.muted,
                  fontSize: 12,
                  height: 1.7,
                ),
              ),
            ),
          Expanded(
            child: StageCardScroller(
              key: const ValueKey('cardlive-library-scroll'),
              scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
              padding: EdgeInsets.fromLTRB(
                horizontal ? 16 : 12,
                0,
                horizontal ? 16 : 12,
                12,
              ),
              itemCount: monsterCatalog.length,
              separatorBuilder: (_, _) => SizedBox(
                width: horizontal ? 8 : 0,
                height: horizontal ? 0 : 8,
              ),
              itemBuilder: (context, index) {
                final monster = monsterCatalog[index];
                final available =
                    ResourceModel.getModelAssetByPassword(monster.code) != null;
                final count = controller.actors
                    .where((a) => a.monster.id == monster.id)
                    .length;
                return SizedBox(
                  width: horizontal ? 230 : null,
                  child: Material(
                    color: count > 0
                        ? const Color(0xFF2A3026)
                        : const Color(0xFF20241F),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      key: ValueKey('cardlive-monster-${monster.id}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          showMonsterCardPreview(context, monster, controller),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: SizedBox(
                                width: 48,
                                height: 70,
                                child: Image.network(
                                  EnvConfig.production.getCardImageUrl(
                                    monster.code,
                                  ),
                                  fit: BoxFit.cover,
                                  cacheWidth: 144,
                                  errorBuilder: (_, _, _) => ColoredBox(
                                    color: monster.accent.withValues(
                                      alpha: 0.1,
                                    ),
                                    child: Icon(
                                      Icons.auto_awesome,
                                      color: monster.accent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    monster.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: available
                                          ? StageStyle.text
                                          : StageStyle.muted,
                                      fontSize: 13,
                                      height: 1.4,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    !available
                                        ? '模型待加入'
                                        : count > 0
                                        ? '已在舞台'
                                        : controller.isFull
                                        ? '舞台已满 · 请先退场'
                                        : '添加到舞台',
                                    style: TextStyle(
                                      color: available
                                          ? StageStyle.gold
                                          : StageStyle.muted,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (available)
                              Padding(
                                padding: EdgeInsets.only(left: 6),
                                child: IconButton(
                                  key: ValueKey('cardlive-add-${monster.id}'),
                                  tooltip: count > 0
                                      ? '已在舞台'
                                      : controller.isFull
                                      ? '舞台已满'
                                      : '添加到舞台',
                                  onPressed: count > 0
                                      ? null
                                      : () => addMonsterToStage(
                                          context,
                                          controller,
                                          monster,
                                        ),
                                  icon: Icon(
                                    count > 0
                                        ? Icons.check_circle_outline
                                        : Icons.add_circle_outline,
                                    color: count > 0
                                        ? StageStyle.muted
                                        : StageStyle.gold,
                                    size: 20,
                                  ),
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
          ),
        ],
      ),
    );
  }
}
