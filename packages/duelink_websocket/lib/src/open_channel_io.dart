import 'package:web_socket_channel/io.dart';

/// 对局等待操作时也保持链路活跃，使用协议层 Ping，不发送游戏指令。
IOWebSocketChannel openChannel(Uri address) => IOWebSocketChannel.connect(
  address,
  pingInterval: const Duration(seconds: 15),
);
