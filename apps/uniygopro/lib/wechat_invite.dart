// fluwx 依赖 dart:io，Web 端保留浏览器的系统分享。
export 'wechat_invite_stub.dart'
    if (dart.library.io) 'wechat_invite_native.dart';
