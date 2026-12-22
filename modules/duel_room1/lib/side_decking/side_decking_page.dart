import 'package:biz/duel/room/duel_room_provider.dart';
import '../widgets/arena.dart';
import 'package:duel_room1/side_decking/widgets/side_decking_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    return Arena(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 740;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              wide ? 74 : 14,
              wide ? 26 : 64,
              wide ? 74 : 14,
              wide ? 28 : 66,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1110),
              child: room.sidingSubmitted && room.selfType.isDuelist
                  ? SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const ArenaHeading(
                            '换备完成，等待对手',
                            'SIDE DECK',
                            size: 24,
                          ),
                          const SizedBox(height: 18),
                          ArenaAction(
                            label: '重置并重新换备',
                            primary: false,
                            icon: Icons.restart_alt,
                            onPressed: notifier.resetSiding,
                          ),
                        ],
                      ),
                    )
                  : SideDeckingPanel(
                      isDuelist: room.selfType.isDuelist,
                      sidingMain: room.sidingMain,
                      sidingExtra: room.sidingExtra,
                      sidingSide: room.sidingSide,
                      sidingInitFailed: room.sidingInitFailed,
                      onRetryInit: notifier.retrySidingInit,
                      baselineMainCount: room.sidingBaseline?.main.length ?? 0,
                      baselineExtraCount:
                          room.sidingBaseline?.extra.length ?? 0,
                      baselineSideCount: room.sidingBaseline?.side.length ?? 0,
                      onMoveCard: notifier.moveSidingCard,
                      onReset: notifier.resetSiding,
                      onConfirm: () => _confirm(context, ref),
                    ),
            ),
          );
        },
      ),
    );
  }
}
