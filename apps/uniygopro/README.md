apps/uniygopro/lib 页面域目录（参考 modules/duel_room1 的按域拆分）
apps/uniygopro/lib/create_room 建房页（匹配/好友/练习/自由四页签）+ 模式与房间模型 + MatchStore/MatchService
apps/uniygopro/lib/home 主页、比赛观看、设置弹层 + 观战服务
apps/uniygopro/lib/login 登录页 + MyCard 认证弹窗/门控
apps/uniygopro/lib/splash 开屏页
apps/uniygopro/lib/ui 四个页面共用的设计令牌、画布、交互件与音效
apps/uniygopro/lib/util SnackBar 等通用工具
apps/uniygopro/lib/config 路由与服务器配置
apps/uniygopro/lib/widgets 其他通用组件

## 启动三屏（开屏 → 登录 → 主页）

设计稿：Ardot 文件 744179416852082「uniygopro · 六屏界面（844×390）」的
01 开屏 / 02 登录 / 03 主页（含对战模式、比赛观看、设置弹窗）。

- 路由：`Routes.splash` → `Routes.login` → `Routes.home`（`/home`）；应用以 `/splash` 为初始路由，`/` 重定向到 `/home`。
- 旧版服务器列表页已移除；`/` 即主页。
- 设计令牌：`ui/duel_theme.dart`（颜色、字体回退链、字号）；
  画布与背景装饰：`ui/duel_canvas.dart`（844×390 设计坐标按可用空间铺满）；
  交互件与音效：`ui/duel_controls.dart` / `ui/duel_sound.dart`。
- 页面：`splash/`、`login/`、`home/`。
- 登录：`MyCardAccountNotifier.signIn`（account_mycard），「记住账号」只持久化用户名；
  游客可直接进入主页，竞技/休闲匹配会要求登录。
- 设置弹窗底部提供「退出账号」（仅登录态显示）：清除本地登录态并回到游客态，
  需要重新登录时点击左上玩家条。
- 「建房」页（`/create-room`，create_room/create_room_page.dart）：底部四页签 +
  左侧模式圆钮 + 中央匹配盘（外圈 24s 顺时针、内圈 18s 逆时针）。
  匹配页签直接调用 MyCard `/ygopro/match`，盘上显示等待秒数、可点击取消，
  成功后带参数进入决斗房间；主页匹配条的「开始匹配」会进入本页并自动开始。
  好友对战：左侧模式 + 规则设置（卡片允许/大师规则/初始 LP/手牌/抽卡/时限/禁限卡表/复选框）；
  好友对战的「怀旧服」可切换 408、1103 和 1209。408 使用 Koishi 专服，1103 原生端使用 [Nexus 联机地址](http://121.4.34.71:7922/intro.html) `121.4.34.71:7911`，Web 端通过 [Nexus 官网](https://ocg1103nexus.com/) 打开房间，使用其[公开的 WSS 配置](https://ocg1103nexus.com/duel-config.js)。
  1209 使用所选社区服，按 2012.9.1 卡表哈希查找 LF 序号，指定大师规则 2。缺表时停止建房，双方需自行约定卡池范围并核对房间规则。
  练习：对局设置（大师规则/初始 LP/不切洗）；自由房间：环境签 + 环境设置面板，中央盘创建房间。
  页面右上角「加入房间 · 扫码」挂在页壳上（四个页签都可用）：扫好友邀请二维码或粘贴邀码进房，
  移动端取景，桌面/Web 走粘贴。
- 「比赛观看」为页面内弹层（home/watch_sheet.dart，数据来自 SpectateService）；
  「设置」为页面内弹层（画面/音效/对局/账号，账号页可退出登录）。
  对局页覆盖旧版全部选项：决斗场地 2D/3D、连锁1 动画、自动怪兽/魔陷位、
  观战回放模式与速度、2D/3D 场景预览（Web 隐藏 GPU 相关项）。
- 底部页签：比赛观看、卡组、战绩、商店、活动、鉴赏（怪兽动画 / card-live）。
  公告、精选卡、DP/GEM、延迟为展示位常量（`home/home_models.dart`），接服务端时替换数据源。
- 字体：设计稿使用 Noto Serif SC / Noto Sans SC / Inter，仓库未内置这些字体，
  通过系统字体回退链近似；缺少对应衬线字体的平台（如 Web）会落到无衬线体。

## 微信好友邀请

等候室分享和复制链接在设置 `INVITE_ORIGIN` 后使用 HTTPS 短链，二维码保留离线邀请码。未配置时沿用原有分享方式。分享会把房间凭证交给配置的邀请服务，拿到邀请链接的人在有效期内都可读取凭证。房主退出或服务器关闭房间不会自动撤销邀请。

1. 按[短链服务部署说明](../../servers/duel_invite_server/README.md)部署服务。在同一个 HTTPS 域名根目录托管 Flutter Web，构建时传入 `flutter build web --dart-define=INVITE_ORIGIN=https://invite.example.com`，将示例域名替换为实际域名。
2. 按[系统链接配置](INVITE_LINKS.md)配置 Android、iOS，再按[微信分享配置](WECHAT_INVITE.md)设置 AppID、签名及 Universal Link。公众号密钥仅在服务端配置。
3. 在仓库根目录运行 `dart run apps/uniygopro/tool/invite_smoke.dart`。脚本临时启动本地 Python 服务并验证短链、H5 及客户端解析，不发起真实对局或微信消息。
