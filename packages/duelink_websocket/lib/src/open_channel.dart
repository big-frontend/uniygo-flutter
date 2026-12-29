import 'package:web_socket_channel/web_socket_channel.dart';

/// 浏览器自行管理 WebSocket 心跳。
WebSocketChannel openChannel(Uri address) => WebSocketChannel.connect(address);
