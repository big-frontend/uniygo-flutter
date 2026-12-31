# 房间邀请的系统链接

以下命令在 `apps/uniygopro` 目录执行。将 `invite.example.com` 换成邀请服务和 Web 客户端共用的 HTTPS 域名。三端编译时均传入相同的 `--dart-define=INVITE_ORIGIN=https://invite.example.com`。未配置时保留原邀请方式。

## Android

Gradle 从 Flutter 的编译参数读取域名，只注册 `/i/` 路径。邀请服务的 `/.well-known/assetlinks.json` 应包含包名 `com.e.uniygopro` 和实际安装包签名证书的 SHA-256 指纹。通过 Play 分发时使用应用签名证书。测试安装包与正式包签名不同时，建议用单独测试域名。

```sh
flutter build apk --release --dart-define=INVITE_ORIGIN=https://invite.example.com
adb shell pm get-app-links com.e.uniygopro
adb shell am start -a android.intent.action.VIEW -d 'https://invite.example.com/i/REPLACE_WITH_VALID_ID'
```

Android 12 及以上可通过第二条命令确认域名状态为 verified。最后一条用当前仍有效的邀请 ID 验证。不要指定包名，以便测试系统是否默认路由到应用。

## iOS

在 Apple Developer 中为 App ID 启用 Associated Domains，更新签名描述文件。复制可选的本地配置并将 `INVITE_HOST` 改成域名，省略协议及路径。此配置会启用 `Runner/Runner.entitlements`，同时覆盖 Debug、Profile、Release。CI 在构建前生成同名配置。

```sh
cp ios/Flutter/Invite.xcconfig.example ios/Flutter/Invite.xcconfig
# 修改文件中的 INVITE_HOST 后构建
flutter build ios --dart-define=INVITE_ORIGIN=https://invite.example.com
```

在邀请域名的 `/.well-known/apple-app-site-association` 登记签名授权中的完整 application-identifier（通常为团队 ID 加 `.com.e.uniygopro`），匹配 `/i/*` 和微信回调的 `/wechat/*`。部署后重新安装，在备忘录中点击有效邀请链接验证冷启动、热启动。两个平台的关联文件须经 HTTPS 直接返回 JSON，避免重定向。

## Web

同域根目录部署带相同编译参数的 Flutter Web 产物。落地页跳转到 `/?invite=有效ID`，应用初始化前读取查询参数。服务端保留 `/i/`、`/api/invites` 和 `/.well-known/` 路由。Web 仅支持浏览器可连接的房间。
