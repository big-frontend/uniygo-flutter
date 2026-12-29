import 'package:biz/duel/states/duel_room_state.dart';
import 'package:duelink/duelink.dart';
import 'package:biz/duel/room/lobby_resume.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('只在切后台恢复后允许重试一次', (tester) async {
    final resume = LobbyResume();
    addTearDown(resume.dispose);
    final change = tester.binding.handleAppLifecycleStateChanged;
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.resumed);
    expect(resume.consume(), isFalse);
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.paused);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.resumed);
    expect(resume.consume(), isTrue);
    expect(resume.consume(), isFalse);
  });

  const lost = RoomDisconnected(
    reason: 'closed',
    lastStage: RoomInDuel(isFirstTurn: true),
  );
  final remote = Uri.parse('wss://example.test');
  testWidgets('远程 AI 对局断线等到前台再重进一次，本地 AI 不重进', (tester) async {
    final resume = LobbyResume();
    addTearDown(resume.dispose);
    final change = tester.binding.handleAppLifecycleStateChanged;
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.paused);
    expect(await resume.shouldRecover(lost, Uri.parse('ai://local')), isFalse);
    bool? result;
    final pending = resume
        .shouldRecover(lost, remote)
        .then((value) => result = value);
    await tester.pump();
    expect(result, isNull);
    change(AppLifecycleState.hidden);
    change(AppLifecycleState.inactive);
    change(AppLifecycleState.resumed);
    await pending;
    expect(result, isTrue);
    expect(await resume.shouldRecover(lost, remote), isFalse);
  });

  test('恢复已有对手或已提交卡组的房间不重复召唤 AI', () {
    const room = DuelRoomState(
      stage: RoomInLobby(
        selfType: PlayerType.player1,
        isHost: true,
        options: RoomOptions(),
      ),
      selfType: PlayerType.player1,
    );
    expect(room.shouldAutoCallAi, isTrue);
    expect(
      room
          .copyWith(players: [const PlayerInfo(name: 'Bot', pos: 1)])
          .shouldAutoCallAi,
      isFalse,
    );
    expect(
      room
          .copyWith(
            submittedDeck: (main: <int>[1], extra: <int>[], side: <int>[]),
          )
          .shouldAutoCallAi,
      isFalse,
    );
  });
}
