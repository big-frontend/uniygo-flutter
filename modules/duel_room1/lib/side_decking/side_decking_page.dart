import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:duel_room1/layout/duel_room_layout.dart';
import 'package:duel_room1/side_decking/widgets/side_decking_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:duel_room1/theme/duel_theme.dart';

/// ⑦ 换备页。
class SideDeckingPage extends ConsumerWidget {
  const SideDeckingPage({super.key});

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    String? error;
    try {
      error = await ref.read(duelRoomProvider.notifier).confirmSiding();
    } catch (e) {
      error = '换备提交失败: $e';
    }
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(duelRoomProvider);
    final notifier = ref.read(duelRoomProvider.notifier);
    final layout = DuelRoomLayout.of(context);
    return ColoredBox(
      color: DuelTheme.panelHigh,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(layout.pagePadding),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: layout.viewport.width - layout.pagePadding * 2,
                maxHeight: layout.viewport.height - layout.pagePadding * 2,
              ),
              child: SingleChildScrollView(
                child: SideDeckingPanel(
                  isDuelist: room.selfType.isDuelist,
                  sidingMain: room.sidingMain,
                  sidingExtra: room.sidingExtra,
                  sidingSide: room.sidingSide,
                  sidingInitFailed: room.sidingInitFailed,
                  onRetryInit: notifier.retrySidingInit,
                  baselineMainCount: room.sidingBaseline?.main.length ?? 0,
                  baselineExtraCount: room.sidingBaseline?.extra.length ?? 0,
                  baselineSideCount: room.sidingBaseline?.side.length ?? 0,
                  onMoveCard: notifier.moveSidingCard,
                  onReset: notifier.resetSiding,
                  onConfirm: () => _confirm(context, ref),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
