import 'package:biz/widgets/share_invite_button.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'config/route.dart';
import 'invite_api.dart';
import 'invite_entry.dart';
import 'invite_links.dart';
import 'wechat_invite.dart';

/// 在应用路由处理初始地址前订阅邀请。其余初始化由 [App] 完成。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (InviteApi.instance.base != null) {
    final entry = InviteEntry.instance;
    ShareInviteButton.publish = InviteApi.instance.publish;
    ShareInviteButton.wechat = shareWechatInvite;
    initInviteLinks(entry.receive);
    initWechatInvite(entry.receive);
    router.routerDelegate.addListener(entry.schedule);
  }
  runApp(const App());
}
