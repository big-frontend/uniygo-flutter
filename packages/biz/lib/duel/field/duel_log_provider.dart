import 'package:applog/console.dart' as console;
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'duel_board_provider.dart';
import 'duel_hud_provider.dart';
import '../states/duel_log_state.dart';

part 'duel_log_provider.g.dart';

/// 战报 Notifier：只负责追加/清空，不参与任何对局判定。
@Riverpod(keepAlive: true)
class DuelLogNotifier extends _$DuelLogNotifier {
  @override
  DuelLogState build() => const DuelLogState();

  /// 追加一条战报。
  ///
  /// [player] 非空时按引擎玩家编号解析出玩家名做前缀——名字解析需要
  /// 座位锚点（board）与玩家列表/回合数（hud），这里只 read 不 watch。
  void addLog(String log, {int? player}) {
    final text = player == null
        ? log
        : '${_nameOf(player)} ' + log;
    if (kDebugMode) {
      console.log('Duel log: $text');
    }
    var logs = state.logs;
    if (logs.length >= maxDuelLogs) {
      logs = logs.sublist(logs.length - maxDuelLogs + 1);
    }
    state = state.copyWith(logs: [...logs, text]);
  }

  /// 新对局开始：清空上一局战报。
  void clearForNewDuel() {
    if (state.logs.isEmpty) return;
    state = state.copyWith(logs: const []);
  }

  String _nameOf(int player) {
    final board = ref.read(duelBoardProvider);
    final hud = ref.read(duelHudProvider);
    return board.playerNameOf(player, hud.players, turnCount: hud.turnCount);
  }
}
