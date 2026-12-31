import 'dart:io';

import 'package:flutter/services.dart';
import 'package:fluwx/fluwx.dart';

import 'invite_api.dart';

const _appId = String.fromEnvironment('WECHAT_APP_ID');
const _universalLink = String.fromEnvironment('WECHAT_UNIVERSAL_LINK');
const _timeout = Duration(seconds: 5);
Future<Fluwx?>? _ready;

void initWechatInvite(void Function(String) onLink) {
  if (_appId.isEmpty || !(Platform.isAndroid || Platform.isIOS)) return;
  if (Platform.isIOS && !_universalLink.startsWith('https://')) return;
  _ready ??= _register(onLink);
}

String? wechatInviteLink(WeChatResponse event, InviteApi api) {
  final link = switch (event) {
    WeChatShowMessageFromWXRequest() => event.extMsg,
    WeChatLaunchFromWXRequest() => event.extMsg,
    _ => null,
  };
  return link != null && api.idOf(link) != null ? link : null;
}

Future<Fluwx?> _register(void Function(String) onLink) async {
  try {
    final wx = Fluwx();
    wx.addSubscriber((event) {
      final link = wechatInviteLink(event, InviteApi.instance);
      if (link != null) onLink(link);
    });
    final ok = await wx
        .registerApi(appId: _appId, universalLink: _universalLink)
        .timeout(_timeout);
    if (!ok) return null;
    // 首次启动时回调可能早于 Flutter 的消息监听。
    await wx.attemptToResumeMsgFromWx().timeout(_timeout);
    return wx;
  } on Exception {
    return null;
  }
}

/// SDK 接受分享请求即返回 true。不可用时由邀请按钮回退到系统分享。
Future<bool> shareWechatInvite(String url) async {
  if (InviteApi.instance.idOf(url) == null) return false;
  try {
    final wx = await _ready;
    if (wx == null || !await wx.isWeChatInstalled.timeout(_timeout)) {
      return false;
    }
    final image = await rootBundle.load('assets/wechat_invite.png');
    return await wx
        .share(
          WeChatShareWebPageModel(
            url,
            title: 'UniYGOPro · 邀请你来决斗',
            description: '好友已创建对战房间，点击邀请加入决斗。',
            thumbData: image.buffer.asUint8List(
              image.offsetInBytes,
              image.lengthInBytes,
            ),
          ),
        )
        .timeout(_timeout);
  } on Exception {
    return false;
  }
}
