# ygo_voice_server

YGO 决斗实时语音的**信令服务**（Dart Frog）。采用免费方案：WebRTC P2P 传输音频，
本服务只做房间管理与 SDP / ICE 候选转发，**音频不经过服务器**，零媒体带宽成本。

独立于 `ygo_resource_server` 部署：语音是长连接、内存态房间表，与资源服务的
REST 无状态模型不同，拆开后互不影响，资源服务仍可正常横向扩容。

## 端点

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/` | 服务自述与端点清单 |
| GET | `/voice/config` | 返回 ICE 服务器（默认公共 STUN，可配 TURN）与信令路径 |
| WS | `/voice/ws?room=&peer=[&token=]` | 语音信令房间：加入/离开通知 + SDP/ICE 候选转发 |

单房间上限 4 人（1v1 双方 + 2 名观战旁听）；同一 `peer` 重复加入视为重连，替换旧连接。

### 信令消息（JSON 文本帧）

- 服务端 → 客户端：
  - `{"type":"peers","self":"me","peers":["a"],"iceServers":[...]}` 加入成功
  - `{"type":"peer-joined","peer":"x"}` 新成员加入
  - `{"type":"peer-left","peer":"x"}` 成员离开
  - `{"type":"signal","from":"x","data":{...}}` 转发的信号
  - `{"type":"error","error":"room_full","fatal":true}` 加入失败
  - `{"type":"pong"}` 心跳回复
- 客户端 → 服务端：
  - `{"type":"signal","to":"<peer>","data":{...}}`（省略 `to` 为广播）
  - `{"type":"ping"}`
  - `data.kind` 取 `offer` / `answer` / `candidate` / `bye`

### 环境变量（均可选）

| 变量 | 作用 | 默认 |
|---|---|---|
| `VOICE_SIGNAL_TOKEN` | 设置后 WS 必须带同值 `token` 查询参数 | 不校验 |
| `VOICE_STUN_URLS` | 逗号分隔的 STUN 地址 | Google + Cloudflare 公共 STUN |
| `VOICE_TURN_URL` / `VOICE_TURN_USERNAME` / `VOICE_TURN_CREDENTIAL` | 对称 NAT 兜底用的 TURN 中继 | 未配置（仅 STUN） |

免费 TURN 来源：Metered Open Relay（每月 20GB）、ExpressTURN、Cloudflare TURN，
或自建 coturn（Oracle Always Free / Google Cloud 免费机皆可）。

## 目录结构

```
routes/
  index.dart                服务自述
  voice/
    _middleware.dart        注入进程内单例 VoiceHub
    config.dart             GET /voice/config
    ws.dart                 WS /voice/ws（shelf_web_socket 升级）
lib/
  http_utils.dart           统一错误 JSON
  services/
    voice_hub.dart           房间中心（纯内存、仅转发）
    voice_socket_session.dart 单条 WS 会话的消息解析与清理
    voice_ice_config.dart    STUN/TURN 环境变量解析
test/
  routes/voice_test.dart
  services/voice_hub_test.dart
  services/voice_socket_session_test.dart
```

## 本地运行

```bash
cd servers/ygo_voice_server
dart pub get
dart_frog dev --port 8080      # 默认 8080；被占用时换端口
dart test                      # 单元测试
```

客户端在 `packages/voice_chat`（`VoiceCallController` + `WebRtcVoiceMediaEngine`），
决斗房间工具栏的麦克风按钮打开语音面板。连接地址通过编译期变量指定：

```bash
flutter run --dart-define=VOICE_SIGNAL_URL=ws://<电脑局域网IP>:8080
# 服务端开启 VOICE_SIGNAL_TOKEN 时再加：
#   --dart-define=VOICE_SIGNAL_TOKEN=<口令>
```

未配置 `VOICE_SIGNAL_URL` 时默认 `ws://127.0.0.1:8080`（仅本机调试）。
浏览器 Web 端只有 `localhost` 或 HTTPS 是安全上下文，局域网 HTTP 页面无法调用麦克风。

## 部署到 Cloud Run

```bash
cd servers/ygo_voice_server
export GCP_PROJECT_ID=<你的 GCP 项目 ID>
./deploy_cloud_run.sh
```

- 房间成员表保存在**进程内存**：脚本默认 `--max-instances=1`，多实例部署时同一房间
  的玩家可能落到不同实例而互相发现不了；需要横向扩容时先把房间表换成 Redis 等共享存储。
- Cloud Run 支持 WebSocket，连接最长 60 分钟（脚本 `--timeout 3600s`），断线后客户端
  重新加入即可。
- 也可部署到任意支持 Docker / 常驻进程并允许公网访问的平台；如果只需要固定地址且
  不想操心容器，可放在小 VPS 上用 `dart compile exe` 直接跑。
