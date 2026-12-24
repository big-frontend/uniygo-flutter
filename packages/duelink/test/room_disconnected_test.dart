/// 断线房态映射与重连参数缓存。
///
/// 背景：ygopro 的 socket 就是会话，服务端关连接/网络重置时若直接映射成
/// RoomNotJoined，页面会把「掉线」当成「玩家主动离房」——房间连同对局一起
/// 被销毁，玩家没有任何重连余地。这里固定三类行为：
/// 1. 非预期断开 → RoomDisconnected（携带断线前阶段）；
/// 2. 主动 disconnect → 仍然是 RoomNotJoined（页面按原逻辑导航）；
/// 3. rejoin 用缓存的地址与房间口令重新连接进房。
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:duelink/duelink.dart';
import 'package:test/test.dart';

class _FakeConnection implements DuelConnection {
  final _stateCtrl = StreamController<ConnectionState>.broadcast(sync: true);
  final _msgCtrl = StreamController<YgoStocMsg>.broadcast(sync: true);
  final List<YgoCtosMsg> sent = [];
  Uri? lastAddress;
  int connectCount = 0;

  @override
  Future<void> connect(Uri address) async {
    lastAddress = address;
    connectCount++;
    _stateCtrl.add(ConnectionConnecting());
    _stateCtrl.add(ConnectionConnected());
  }

  @override
  void send(YgoCtosMsg data) => sent.add(data);

  @override
  Stream<YgoStocMsg> get messages => _msgCtrl.stream;

  @override
  Future<void> disconnect() async => _stateCtrl.add(ConnectionDisconnected());

  @override
  Stream<ConnectionState> get state => _stateCtrl.stream;

  /// 模拟服务端关连接 / 网络重置：只发状态，不发任何消息。
  void drop() => _stateCtrl.add(ConnectionDisconnected());

  /// 模拟 socket 层报错（RST / 超时）：真实客户端上是 onError，
  /// 之后通常还会跟一个 onDone。
  void fail(String message) =>
      _stateCtrl.add(ConnectionError(message: message));

  void emit(YgoStocMsg msg) => _msgCtrl.add(msg);
}

class _TestService extends BaseDuelService {
  _TestService(super.connection);
}

void main() {
  late _FakeConnection conn;
  late _TestService service;
  late List<RoomStage> stages;
  late StreamSubscription<RoomStage> sub;

  setUp(() {
    conn = _FakeConnection();
    service = _TestService(conn);
    stages = [];
    sub = service.onRoomStageChange.listen(stages.add);
  });

  tearDown(() async {
    await sub.cancel();
  });

  /// 房态流是普通广播流（非 sync），事件在微任务里派发。
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> join() async {
    await service.connect(Uri.parse('tcp://127.0.0.1:2330'));
    service.enterRoom('AI,MR5,NF');
    conn.emit(YgoStocMsg.joinGame(const StocJoinGame()));
    await settle();
  }

  test('换备清除大厅准备位，提交回执与对手就绪互不替代', () async {
    await join();
    conn.emit(YgoStocMsg.hsPlayerEnter(const StocHsPlayerEnter(name: 'B', pos: 1)));
    void ready(int value) => conn.emit(
      YgoStocMsg.hsPlayerChange(StocHsPlayerChange.decode(Uint8List.fromList([value]))),
    );
    ready(0x19);
    await settle();
    expect(stages.last.players.single.ready, isTrue);

    conn.emit(YgoStocMsg.changeSide());
    conn.emit(YgoStocMsg.duelStart());
    await settle();
    expect((stages.last as RoomSideDecking).submissionAccepted, isTrue);
    expect(stages.last.players.single.ready, isFalse);

    ready(0x19);
    conn.emit(YgoStocMsg.hsWatchChange(const StocHsWatchChange(count: 3)));
    await settle();
    expect((stages.last as RoomSideDecking).submissionAccepted, isTrue);
    expect(stages.last.players.single.ready, isTrue);
    ready(0x1a);
    await settle();
    expect(stages.last.players.single.ready, isFalse);
    conn.emit(YgoStocMsg.selectTp());
    await settle();
    expect(stages.last, isA<RoomSelectingTurn>());
  });

  test('非预期断开 → RoomDisconnected，且保留断线前阶段', () async {
    await join();
    expect(stages.last, isA<RoomJoined>());

    conn.drop();
    await settle();

    final last = stages.last;
    expect(last, isA<RoomDisconnected>());
    expect((last as RoomDisconnected).lastStage, isA<RoomJoined>());
    expect(last.wasInDuel, isFalse);
  });

  test('房间内 socket 报错 → 按断线处理，不落 RoomError', () async {
    await join();

    conn.fail('Connection reset by peer');
    await settle();

    expect(
      stages.whereType<RoomError>(),
      isEmpty,
      reason: '房间内的 socket 错误不该翻成 RoomError（会覆盖断线前阶段并弹红条）',
    );
    final last = stages.last;
    expect(last, isA<RoomDisconnected>());
    expect((last as RoomDisconnected).lastStage, isA<RoomJoined>());
  });

  test('报错后紧跟的断开事件不重复落断线态', () async {
    await join();

    conn.fail('reset');
    conn.drop();
    await settle();

    expect(stages.whereType<RoomDisconnected>().length, 1);
    expect(
      (stages.last as RoomDisconnected).lastStage,
      isA<RoomJoined>(),
      reason: 'lastStage 不能被断线态自身覆盖',
    );
  });

  test('未进房时的连接错误仍然报 RoomError', () async {
    conn.fail('Connection refused');
    await settle();

    expect(stages.last, isA<RoomError>());
  });

  test('主动 disconnect → 仍是 RoomNotJoined（保持离房导航语义）', () async {
    await join();

    await service.disconnect();
    await settle();

    expect(stages.last, isA<RoomNotJoined>());
  });

  test('连接已断后主动 disconnect 也补发 RoomNotJoined（避免页面等不到导航）', () async {
    await join();
    conn.drop();
    await settle();
    expect(stages.last, isA<RoomDisconnected>());

    await service.disconnect();
    await settle();

    expect(stages.last, isA<RoomNotJoined>());
  });

  test('rejoin 用缓存的地址与口令重新进房', () async {
    await join();
    expect(service.canRejoin, isTrue);
    final before = conn.sent.length;

    await service.rejoin();

    expect(conn.connectCount, 2);
    expect(conn.lastAddress.toString(), 'tcp://127.0.0.1:2330');
    expect(conn.sent.length, before + 1,
        reason: '重连后应重新发送 CTOS_JOIN_GAME');
  });

  test('未连接过时 canRejoin 为 false（页面不该给重连按钮）', () {
    expect(service.canRejoin, isFalse);
  });
}
