# UniYGOPro 邀请服务

使用 Python 3.10+ 标准库与 SQLite，单实例部署。客户端和 Web 均设置
`--dart-define=INVITE_ORIGIN=https://play.example.com`，将示例域名换成自己的域名。
Flutter Web 静态文件放在同域名根路径，邀请页和 API 单独反向代理。微信内需要用户点击开放标签按钮。

## 启动与验证

```sh
cd servers/duel_invite_server
python3 -m unittest -v
umask 077
export INVITE_ORIGIN=https://play.example.com
export INVITE_DB="$PWD/invites.sqlite3"
export INVITE_TTL=1800
python3 server.py
```

服务默认只监听 127.0.0.1:8090，端口可用 PORT 修改。线上用独立低权限用户和进程管理器运行，SQLite 路径必须位于非公开可写持久卷。数据库包含房间凭证，持有链接者均可获取，切勿将账号或登录密钥放入房间字段。过期后立即拒绝读取，每分钟清理。服务只保存邀请，不能验证房主身份或检测实际房间是否已关闭。公开创建接口应在网关限流，并关闭含短码的访问日志及缓存。

```sh
curl -i http://127.0.0.1:8090/api/invites -H 'Content-Type: application/json' \
  -d '{"room":"TM5,NF#123456","h":"koishi.momobako.com","p":7211}'
# 返回 201 {"id":"..."}，替换下方 ID
curl http://127.0.0.1:8090/api/invites/ID
curl http://127.0.0.1:8090/i/ID
```

Nginx 示例，第一行放 http 块，其他放在已有 TLS server 块。保留原请求路径及查询参数用于微信签名。根路径的 invite 查询参数也属于敏感信息。

```nginx
limit_req_zone $binary_remote_addr zone=invites:10m rate=2r/s;

location ~ ^/(api/invites(/|$)|i/|\.well-known/(assetlinks\.json|apple-app-site-association)$) {
    access_log off;
    limit_req zone=invites burst=12 nodelay;
    client_max_body_size 2k;
    proxy_pass http://127.0.0.1:8090;
}
location / {
    access_log off;
    root /srv/uniygopro/build/web;
    try_files $uri $uri/ /index.html;
}
```

## 域名关联和微信

| 服务端变量 | 内容 |
|---|---|
| ANDROID_SHA256 | Android 发布证书 SHA-256 指纹，冒号分隔，多个指纹用逗号分隔 |
| IOS_TEAM_ID | Apple 应用标识前缀，通常为开发团队 ID |
| WX_OFFICIAL_APP_ID、WX_OFFICIAL_SECRET | 已获开放标签权限的公众号 AppID 与密钥，仅在服务端注入 |
| WX_MOBILE_APP_ID | 微信开放平台绑定的移动应用 AppID，与客户端保持一致 |
| APP_DOWNLOAD_URL | 可选 HTTPS 下载入口 |

1. 核对包名及 Bundle ID 为 com.e.uniygopro。检查 /.well-known/assetlinks.json 和 /.well-known/apple-app-site-association 通过 HTTPS 无跳转返回 JSON。Apple 路径覆盖 /i/* 和 /wechat/*。
2. 在公众号后台配置 JS 接口安全域名、服务器出口 IP 白名单，按平台要求将验证文本放进 Web 根目录，绑定开放平台移动应用。配置微信移动应用 Universal Link 与客户端一致。服务自行获取并缓存 JS 票据，适合该公众号未与其他服务共享令牌的部署。若已有集中令牌服务，请将 ticket() 对接现有服务以避免重复刷新。
3. 用微信真机打开分享链接，测试已安装、未安装、冷启动和过期。开放标签通过 extinfo 传完整 HTTPS 邀请地址。微信未配置或取票失败仍可使用网页版入口。233 仅支持原生。1103 网页版由 Flutter Web 引导至 Nexus。
4. 线上验证短链到期后 API 返回 404，房间 ID 不出现在页面 HTML。测试使用模拟微信票据，不能代替真机授权联调。
