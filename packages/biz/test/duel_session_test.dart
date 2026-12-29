import 'dart:async';

import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/widgets/duel_session.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends Fake implements IDuelService {
  final closed = Completer<void>();
  int disconnects = 0;

  @override
  Future<void> disconnect() {
    disconnects++;
    return closed.future;
  }
}

void main() {
  testWidgets('连续重开只断开一次，旧连接关闭后才重建房间', (tester) async {
    final service = _Service();
    final key = GlobalKey<DuelSessionState>();
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DuelSession(
          key: key,
          args: const {'roomId': '123'},
          builder: (lifetime) {
            builds++;
            return ProviderScope(
              overrides: [
                duelServiceProvider.overrideWithValue(service),
                roomConnectionLifetimeProvider.overrideWith(lifetime),
              ],
              child: Consumer(
                builder: (_, ref, _) {
                  ref.watch(roomConnectionLifetimeProvider);
                  return const Text('room');
                },
              ),
            );
          },
        ),
      ),
    );
    final state = key.currentState!;
    expect(state.canShare, isTrue);
    unawaited(state.restart());
    unawaited(state.restart());
    await tester.pump();
    await tester.pump();
    expect(service.disconnects, 1);
    expect(builds, 1);
    expect(find.text('room'), findsNothing);
    service.closed.complete();
    await tester.pumpAndSettle();
    expect(builds, 2);
    expect(find.text('room'), findsOneWidget);
  });
}
