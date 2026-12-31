# 微信好友邀请

先部署邀请服务，并让邀请域名的 /wechat/* 也出现在 iOS 应用关联文件中。微信开放平台移动应用与 H5 开放标签使用相同的移动应用 AppID。公众号签名逻辑留在服务端，客户端不需要任何 AppSecret。

1. 在微信开放平台配置 Android 实际签名及 applicationId 和 iOS 实际 Bundle ID。在 iOS 登记回调 Universal Link，例如 `https://invite.example.com/wechat/`，保留末尾斜杠。
2. iOS 复制 `ios/Flutter/Invite.xcconfig.example` 到 `ios/Flutter/Invite.xcconfig`，设置 INVITE_HOST 和 WECHAT_APP_ID，并在签名配置启用 Associated Domains。Android 通过 fluwx 合并微信回调 Activity 和微信包查询声明。
3. 在原有平台构建命令中附加以下参数，替换示例域名和应用 ID。移动应用 ID 必须与 iOS 配置及 H5 按钮完全一致。

```sh
--dart-define=INVITE_ORIGIN=https://invite.example.com \
--dart-define=WECHAT_APP_ID=wxYOUR_MOBILE_APP_ID \
--dart-define=WECHAT_UNIVERSAL_LINK=https://invite.example.com/wechat/
```

分享使用应用图标和网页卡片。若未配置 SDK、设备未安装微信或 SDK 拒绝请求，按钮可回退至系统分享。SDK 接受请求不代表用户已发送。微信网页的打开按钮需要把完整邀请 URL 放入 extinfo。

发布前用签名安装包测试两台手机。先确认微信卡片标题、缩略图和地址，再分别在接收方 App 未启动及已启动时点击网页中的打开按钮，确认每次只进入指定房间一次。另测邀请过期及未安装微信的情况。
