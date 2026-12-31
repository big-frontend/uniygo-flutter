import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluwx/fluwx.dart';
import 'package:uniygopro/invite_api.dart';
import 'package:uniygopro/wechat_invite_native.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('微信两种唤起事件仅接受可信邀请地址', () {
    final api = InviteApi('https://invite.example.com');
    const url = 'https://invite.example.com/i/abcdef1234567890abcdef';
    for (final event in [
      WeChatShowMessageFromWXRequest.fromMap,
      WeChatLaunchFromWXRequest.fromMap,
    ]) {
      expect(wechatInviteLink(event({'extMsg': url}), api), url);
      expect(
        wechatInviteLink(
          event({
            'extMsg': 'https://other.example.com/i/abcdef1234567890abcdef',
          }),
          api,
        ),
        isNull,
      );
      expect(wechatInviteLink(event({}), api), isNull);
    }
  });
  test('分享缩略图可读取，未初始化时可回退系统分享', () async {
    final image = await rootBundle.load('assets/wechat_invite.png');
    expect(image.lengthInBytes, inInclusiveRange(1, 32768));
    expect(
      await shareWechatInvite(
        'https://invite.example.com/i/abcdef1234567890abcdef',
      ),
      isFalse,
    );
  });
}
