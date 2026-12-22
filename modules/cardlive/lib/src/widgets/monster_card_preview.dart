import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:resource_data/env_config.dart';
import 'package:resource_model/resource_model.dart';
import '../monster_catalog.dart';
import '../stage/stage_controller.dart';
import '../themes/stage_style.dart';
import '../util/stage_add_action.dart';
import '../stage/stage_venue_layout.dart';

Future<void> showMonsterCardPreview(
  BuildContext context,
  LiveMonster monster,
  StageController controller,
) => showDialog<void>(
  context: context,
  builder: (context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final present = controller.actors.any(
        (a) => a.monster.code == monster.code,
      );
      final available =
          ResourceModel.getModelAssetByPassword(monster.code) != null;
      return Dialog(
        backgroundColor: StageStyle.panel,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          monster.name,
                          style: const TextStyle(
                            color: StageStyle.text,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭预览',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: math.min(
                      360,
                      MediaQuery.sizeOf(context).height * 0.46,
                    ),
                    child: Image.network(
                      EnvConfig.production.getCardImageUrl(monster.code),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          size: 64,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    monster.description,
                    style: const TextStyle(color: StageStyle.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  if (controller.isFull && !present && available)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        StageVenueLayout.fullMessage,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  FilledButton.icon(
                    key: const ValueKey('cardlive-preview-add'),
                    onPressed: present || !available
                        ? null
                        : () {
                            if (addMonsterToStage(
                              context,
                              controller,
                              monster,
                            )) {
                              Navigator.pop(context);
                            }
                          },
                    icon: Icon(present ? Icons.check : Icons.add),
                    label: Text(
                      present
                          ? '已在舞台'
                          : available
                          ? '添加到舞台'
                          : '模型待加入',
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
