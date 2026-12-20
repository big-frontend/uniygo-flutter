import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 原生连接保持 URL、Host、SNI 和证书校验使用 zgai.tech。
/// 该域名的 DNS 已进入过期停放；同一后端仍可通过 rarnu.xyz 解析抵达。
/// 只替换这个已知服务端口的 TCP 连接地址，自建 URL 和代理保持原路由。
http.Client createDeckHttpClient({
  Future<ConnectionTask<Socket>> Function(String host, int port)? connect,
}) {
  final open =
      connect ?? ((String host, int port) => Socket.startConnect(host, port));
  final io = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..connectionFactory = (uri, proxyHost, proxyPort) async {
      final host =
          proxyHost ??
          (uri.host == 'zgai.tech' && uri.port == 38443
              ? 'rarnu.xyz'
              : uri.host);
      final task = await open(host, proxyPort ?? uri.port);
      // 自定义 connectionFactory 接管 TLS：HTTPS 直连必须显式升级。
      // 代理隧道则由 HttpClient 自行协商 TLS。
      if (uri.scheme != 'https' || proxyHost != null) return task;
      var cancelled = false;
      final secured = task.socket.then((socket) async {
        if (cancelled) {
          socket.destroy();
          throw const SocketException('Connection cancelled');
        }
        final tls = await SecureSocket.secure(socket, host: uri.host);
        if (cancelled) {
          tls.destroy();
          throw const SocketException('Connection cancelled');
        }
        return tls;
      });
      return ConnectionTask.fromSocket(secured, () {
        cancelled = true;
        task.cancel();
      });
    };
  return IOClient(io);
}
