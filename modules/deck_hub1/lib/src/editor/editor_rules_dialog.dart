import 'package:biz/service_singleton.dart';
import 'package:biz/widgets/banlist_detail_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../card_pool/card_pool_env.dart';
import '../deck_theme.dart';
import '../widgets/deck_toolbar.dart';
import 'editor_controller.dart';

/// 从顶栏和分区校验栏进入同一处，避免禁限表占用卡池高度。
class EditorRulesDialog extends ConsumerWidget {
  const EditorRulesDialog({super.key});

  static Future<void> show(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    FocusScope.of(context).unfocus();
    return showDialog<void>(
      useSafeArea: false,
      context: context,
      builder: (_) => UncontrolledProviderScope(
        container: container,
        child: Theme(
          data: DeckCenterTheme.theme,
          child: const EditorRulesDialog(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorControllerProvider);
    final controller = ref.read(editorControllerProvider.notifier);
    final table = controller.resolveBanlist();
    final errors = state.validationErrors;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      constraints: const BoxConstraints(maxWidth: 490),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.shield_outlined,
                  color: DeckCenterTheme.cyan,
                  size: 21,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '规则与校验',
                    style: DeckCenterTheme.textStyle(
                      17,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        const Text('环境'),
                        for (final env in CardPoolEnv.values)
                          DeckFilter(
                            compact: true,
                            label: env.editorLabel,
                            selected: state.environment == env,
                            onPressed: () {
                              if (!state.loadingBanlists) {
                                controller.setEnvironment(env);
                              }
                            },
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: DeckCenterTheme.panelDecoration(
                              color: DeckCenterTheme.panelAlt,
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                isExpanded: true,
                                dropdownColor: DeckCenterTheme.panelAlt,
                                style: DeckCenterTheme.textStyle(14),
                                value:
                                    state.availableBanlists.any(
                                      (t) =>
                                          t.hash == state.selectedBanlistHash,
                                    )
                                    ? state.selectedBanlistHash
                                    : null,
                                hint: Text(
                                  state.loadingBanlists
                                      ? '正在加载…'
                                      : table?.name ?? '选择禁限卡表',
                                  overflow: TextOverflow.ellipsis,
                                ),
                                items: [
                                  for (final entry in state.availableBanlists)
                                    DropdownMenuItem(
                                      value: entry.hash,
                                      child: Text(
                                        entry.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: state.loadingBanlists
                                    ? null
                                    : controller.selectBanlist,
                              ),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: table == null || state.loadingBanlists
                              ? null
                              : () => BanlistDetailDialog.show(
                                  context,
                                  lfTable: table,
                                  cardLoader: ServiceSingleton
                                      .instance
                                      .dataService
                                      .getCard,
                                ),
                          child: const Text('查看卡表'),
                        ),
                      ],
                    ),
                    const Divider(height: 28, color: DeckCenterTheme.border),
                    Text(
                      errors.isEmpty
                          ? '卡组校验通过'
                          : '有 ${errors.length} 项规则提示，仍可保存草稿',
                      style: DeckCenterTheme.textStyle(
                        14,
                        color: errors.isEmpty
                            ? DeckCenterTheme.green
                            : DeckCenterTheme.gold,
                        weight: FontWeight.w600,
                      ),
                    ),
                    for (final error in errors)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          error,
                          style: DeckCenterTheme.textStyle(
                            13,
                            color: DeckCenterTheme.body,
                          ),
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
}
