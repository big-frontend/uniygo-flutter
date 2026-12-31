import 'dart:async';
import 'dart:math' as math;

import 'package:biz/duel/chat/duel_chat_provider.dart';
import 'package:biz/duel/duel_end_reason.dart';
import 'package:biz/duel/field/action_menu_provider.dart';
import 'package:biz/duel/field/card_confirm_provider.dart';
import 'package:biz/duel/field/duel_attack_provider.dart';
import 'package:biz/duel/field/duel_board_provider.dart';
import 'package:biz/duel/field/duel_card_info_provider.dart';
import 'package:biz/duel/field/duel_chain_provider.dart';
import 'package:biz/duel/field/duel_log_provider.dart';
import 'package:biz/duel/field/duel_lp_provider.dart';
import 'package:biz/duel/field/duel_message_router.dart';
import 'package:biz/duel/field/duel_shuffle_provider.dart';
import 'package:biz/duel/field/duel_status_provider.dart';
import 'package:biz/duel/field/inspector_provider.dart';
import 'package:biz/duel/field/random_event_provider.dart';
import 'package:biz/duel/field/select_provider.dart';
import 'package:biz/duel/room/duel_room_provider.dart';
import 'package:biz/duel/room/duel_wakelock.dart';
import 'package:biz/duel/states/duel_room_state.dart';
import 'package:biz/route.dart';
import 'package:biz/service_providers.dart';
import 'package:biz/util/duel_invite.dart';
import 'package:biz/widgets/card_image.dart';
import 'package:biz/widgets/duel_session.dart';
import 'package:biz/widgets/share_invite_button.dart';
import 'package:duelink/duelink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../circuit.dart';
import '../kit.dart';
import '../riding_window.dart';
import 'live_field.dart';
import 'panels.dart';

part 'stages.dart';
part 'paddock.dart';

/// A room owns its subscriptions. Only the network and data services outlive it.
class RidingRoomPage extends StatelessWidget {
  const RidingRoomPage({super.key, required this.args});
  final Map<String, Object?> args;

  @override
  Widget build(BuildContext context) => RidingWindow(
    child: DuelSession(
      args: args,
      builder: (lifetime) => UncontrolledProviderScope(
        container: duelRoomServiceContainer,
        child: ProviderScope(
          overrides: _roomProviders(lifetime),
          child: _RideSession(args),
        ),
      ),
    ),
  );
}

// Biz services are application singletons. Each route owns a new set of duel
// notifiers so a late packet cannot target the next room's selection.
List<Override> _roomProviders(void Function(Ref) lifetime) => [
  roomConnectionLifetimeProvider.overrideWith(lifetime),
  duelRoomProvider.overrideWith(DuelRoomNotifier.new),
  duelChatProvider.overrideWith(DuelChatNotifier.new),
  duelBoardProvider.overrideWith(DuelBoardNotifier.new),
  duelStatusProvider.overrideWith(DuelStatusNotifier.new),
  duelAttackProvider.overrideWith(DuelAttackNotifier.new),
  duelLpProvider.overrideWith(DuelLpNotifier.new),
  duelShuffleProvider.overrideWith(DuelShuffleNotifier.new),
  duelChainProvider.overrideWith(DuelChainNotifier.new),
  duelLogProvider.overrideWith(DuelLogNotifier.new),
  selectProvider.overrideWith(SelectNotifier.new),
  cardConfirmProvider.overrideWith(CardConfirmNotifier.new),
  inspectorProvider.overrideWith(InspectorNotifier.new),
  duelCardInfoProvider.overrideWith(DuelCardInfoNotifier.new),
  randomEventProvider.overrideWith(RandomEventNotifier.new),
  actionMenuProvider.overrideWith(ActionMenuNotifier.new),
  duelMessageRouterProvider.overrideWith(DuelMessageRouter.new),
];

class _RideSession extends ConsumerStatefulWidget {
  const _RideSession(this.args);
  final Map<String, Object?> args;
  @override
  ConsumerState<_RideSession> createState() => _RideSessionState();
}

class _RideSessionState extends ConsumerState<_RideSession> {
  String? failure;
  bool retrying = false, exitRequested = false, invited = false;
  Object? dismissed;
  Timer? joinDeadline;

  @override
  void dispose() {
    joinDeadline?.cancel();
    super.dispose();
  }

  DuelRoomNotifier get driver => ref.read(duelRoomProvider.notifier);

  @override
  void initState() {
    super.initState();
    ref.read(roomConnectionLifetimeProvider);
    unawaited(_connect());
  }

  Future<void> _connect() async {
    final args = widget.args;
    try {
      final service = ref.read(duelServiceProvider);
      // The facade chooses the transport in connect. Subscribe before writing.
      await service.connect(args['uri'] as Uri);
      if (!mounted) return;
      driver
        ..start()
        ..setRoomId(args['roomId'] as String?)
        ..setRoomName(args['roomName'] as String?);
      ref.read(duelChatProvider.notifier).start();
      ref.read(duelMessageRouterProvider.notifier)
        ..start()
        ..startRecording(roomName: args['roomName'] as String?);
      service
        ..setPlayerName(args['username'] as String? ?? 'Guest')
        ..enterRoom(args['serverPassword'] as String? ?? '');
      joinDeadline = Timer(const Duration(seconds: 15), () {
        if (mounted && ref.read(duelRoomProvider).stage is RoomNotJoined) {
          setState(() => failure = '等待房间响应超时');
        }
      });
    } catch (e) {
      if (mounted) setState(() => failure = '连接失败 · $e');
    }
  }

  Future<void> _retry() async {
    if (retrying) return;
    if (ref.read(duelRoomProvider).stage is! RoomDisconnected) {
      await DuelSession.of(context)?.restart();
      return;
    }
    setState(() => retrying = true);
    try {
      await driver.recoverRoom();
    } catch (e) {
      if (mounted) _notify('重连失败 · $e');
    } finally {
      if (mounted) setState(() => retrying = false);
    }
  }

  void _notify(String? message) {
    if (!mounted || message == null || message.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: ink,
          content: Text(message, style: type(17, color: amber)),
        ),
      );
  }

  void _leave() {
    if (!driver.markLeaving()) return;
    context.go(Routes.home);
  }

  @override
  Widget build(BuildContext context) {
    final room = ref.watch(duelRoomProvider);
    final stage = room.stage;
    watchDuelWakelock(ref, stage);
    ref.listen(
      duelRoomProvider.select((r) => r.players),
      (_, players) =>
          ref.read(duelStatusProvider.notifier).syncPlayers(players),
    );
    ref.listen(duelRoomProvider.select((r) => r.errorMessage), (_, message) {
      if (message != null) {
        if (ref.read(duelRoomProvider).stage is RoomNotJoined) {
          failure = message;
        } else {
          _notify(message);
        }
        driver.clearError();
      }
    });
    ref.listen(duelRoomProvider.select((r) => r.stage), (old, next) {
      if (next is! RoomNotJoined) {
        joinDeadline?.cancel();
        failure = null;
      }
      if (old.runtimeType != next.runtimeType) exitRequested = false;
      if (next is RoomDisconnected ||
          next is RoomNotJoined ||
          next is RoomDuelEnded ||
          next is RoomSideDecking) {
        final router = ref.read(duelMessageRouterProvider.notifier);
        if (router.hasPendingWin) router.flushPendingMessages();
      }
      if (next is RoomNotJoined && old is! RoomNotJoined && !driver.isLeaving) {
        failure = '已离开房间';
      }
      if (next is RoomInLobby && !invited && widget.args['aiRoom'] == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted ||
              invited ||
              !ref.read(duelRoomProvider).shouldAutoCallAi) {
            return;
          }
          invited = true;
          ref.read(duelChatProvider.notifier).sendChat('/ai');
        });
      }
    });
    final resultProvider = duelStatusProvider.select((s) => s.duelResult);
    ref.listen(resultProvider, (_, result) {
      if (result != null) {
        driver.recordMatchResult(
          didWin: result['didWin'] == true,
          isDraw: _draw(result),
          result: result,
        );
      }
    });
    final result = ref.watch(resultProvider);
    final finished =
        result != null &&
        !identical(dismissed, result) &&
        (stage is RoomInDuel ||
            stage is RoomDuelEnded ||
            stage is RoomSideDecking ||
            stage is RoomDisconnected ||
            stage is RoomNotJoined);
    final racing = stage is RoomInDuel && !finished;
    // Speed is local presentation. Only confirmed game events drive it.
    final speed = !racing
        ? 82
        : ref.watch(duelAttackProvider.select((a) => a.isActive))
        ? 210
        : ref.watch(duelStatusProvider.select((s) => s.phase)) == DuelPhase.bp
        ? 188
        : 146 +
              math.min(
                    4,
                    ref.watch(duelChainProvider.select((s) => s.chains.length)),
                  ) *
                  11;
    final error = switch (stage) {
      RoomDisconnected(:final reason) => reason,
      RoomError(:final message) => message,
      _ => failure,
    };
    final content = finished
        ? _finish(room, result)
        : error != null
        ? _signal(error, stage is RoomDisconnected)
        : switch (stage) {
            RoomInLobby() => _Paddock(
              room,
              _notify,
              widget.args['aiRoom'] == true ? null : widget.args['uri'] as Uri?,
            ),
            RoomSelectingHand() => _hands(room),
            RoomHandResult() => _reveal(stage),
            RoomSelectingTurn() => const _GridChoice(),
            RoomSideDecking() => _PitStop(room, _notify),
            RoomDuelEnded() => ridePanel('FINISH', '本局已结束', '等待服务器结算', [
              RideButton('返回首页', width: 240, onTap: _leave),
            ]),
            RoomInDuel() => LiveField(
              speed: speed,
              onExit: () => setState(() => exitRequested = true),
            ),
            _ => ridePanel(
              'R2   /   ONLINE',
              stage is RoomNotJoined ? '正在连接房间' : '等待发车',
              room.roomName ?? '骑行决斗',
              [],
            ),
          };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => exitRequested = !exitRequested);
      },
      child: Scaffold(
        backgroundColor: ink,
        // Scaffold gives its body loose constraints. FittedBox needs the full
        // window bounds to scale up beyond the 1920 × 1080 design canvas.
        body: SizedBox.expand(
          child: LayoutBuilder(
            builder: (context, size) {
              final scale = math.min(
                size.maxWidth / 1920,
                size.maxHeight / 1080,
              );
              if (scale <= 0) return const SizedBox.shrink();
              return FittedBox(
                child: SizedBox(
                  width: size.maxWidth / scale,
                  height: size.maxHeight / scale,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Circuit(
                        speed: speed,
                        summon: null,
                        dragon: false,
                        knight: false,
                        motion: !MediaQuery.disableAnimationsOf(context),
                      ),
                      if (!racing) const ColoredBox(color: Color(0x73051227)),
                      content,
                      if (!racing && !finished)
                        Positioned(
                          left: 34,
                          top: 32,
                          child: RideButton(
                            '离房',
                            width: 153,
                            icon: Icons.arrow_back,
                            onTap: () => setState(() => exitRequested = true),
                          ),
                        ),
                      if (exitRequested)
                        ColoredBox(
                          color: Colors.black54,
                          child: ridePanel(
                            'R2   /   EXIT',
                            '离开赛道？',
                            racing ? '中途离开可能会被判负。' : '将断开当前房间连接。',
                            [
                              RideButton(
                                '继续',
                                primary: true,
                                width: 228,
                                onTap: () =>
                                    setState(() => exitRequested = false),
                              ),
                              if (racing && room.selfType.isDuelist)
                                RideButton(
                                  '认输',
                                  width: 180,
                                  onTap: () {
                                    ref.read(duelServiceProvider).surrender();
                                    setState(() => exitRequested = false);
                                  },
                                ),
                              RideButton('退出房间', width: 192, onTap: _leave),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _signal(String reason, bool disconnected) => ridePanel(
    'R2   /   SIGNAL LOST',
    disconnected ? '赛道连接中断' : '无法进入赛道',
    reason,
    [
      RideButton(
        retrying
            ? '正在重连'
            : disconnected
            ? '重新连接'
            : '重新进房',
        width: 268,
        primary: true,
        onTap: retrying ? null : _retry,
      ),
      RideButton('返回首页', width: 192, onTap: _leave),
    ],
  );
  Widget _finish(DuelRoomState room, Map<String, Object?> result) {
    final title = _draw(result)
        ? '平局'
        : result['didWin'] == true
        ? '胜利'
        : '败北';
    return ridePanel(
      'FINISH    /    ${room.matchScoreLabel}',
      title,
      "${result['selfName']}  ${result['selfLp']} LP     /     ${result['opponentName']}  ${result['opponentLp']} LP\n${duelEndReason(result['reason'] as int?)}",
      [
        if (room.stage is RoomSideDecking)
          RideButton(
            '进入换备',
            primary: true,
            width: 264,
            onTap: () => setState(() => dismissed = result),
          ),
        RideButton('返回首页', width: 210, onTap: _leave),
      ],
    );
  }

  Widget _hands(DuelRoomState room) {
    final auto = ref.watch(ygoSettingsProvider.select((s) => s.autoHand));
    final sent = room.myHandResult;
    return handPanel(
      sent != null
          ? '已出${handName(sent)}，等待对手'
          : auto
          ? '自动出拳中'
          : '选择手势，5 秒后随机出拳',
      sent != null || auto ? null : driver.sendHand,
    );
  }
}
