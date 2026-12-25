# duel_room3 横屏决斗房间

设计文档：`docs/superpowers/specs/2026-08-27-duel-room3-3d-duel-scene-design.md`

## 特性

- **flame_3d 场景**：星环背景、分层金属底座、32 个卡槽和中央计时星盘
- **3D 卡片** 牌桌和手牌使用同一世界坐标系，卡图采用纹理平面（CardImageLoader → ImageTexture），
  支持攻击/守备（面内横置）/里侧（卡背）/XYZ 素材堆叠
- **全套 3D 效果**：召唤门+光柱+粒子爆发 / 攻击前扑+光束+命中爆发 /
  伤害数字 billboard / 抽牌飞牌 / 破坏倒地 / 洗牌粒子
- **运镜**：MDPro3 式俯视默认机位 + 召唤推近 + 命中震屏
- **房间流程** 从大厅、猜拳、选攻到入场、对局、战报及换备，服务端阶段决定当前页面。
- **交互** 鼠标悬浮、点按、长按和右键经场地命中测试转为统一操作。手牌、场上卡、牌堆、阶段和题面动作均以当前房间状态为准。
- **房间邀请**：等候厅二维码邀请 + 扫码/粘贴邀码加入（见下文「房间邀请与扫码」）

## 房间邀请与扫码

- 等候厅邀请弹窗的二维码内容是深链
  `uniygo://duel?room=<邀码>&h=<host>&p=<port>`（`packages/biz/lib/util/duel_invite.dart`）。
  `h`/`p` 是房主所在服务器，扫码方据此选用同一环境；老二维码只有 `room`，
  解析时允许缺失。
- `util/invite/qr_scan_dialog.dart` 的 `showRoomQrScanDialog()`：Android/iOS 用
  `mobile_scanner` 实时取景扫二维码；macOS/Windows/Linux/Web 自动退化为
  「粘贴邀请码」，也可以传 `cameraSupported: false` 强制走粘贴。
- 模块只返回扫到的原文；解析、选环境、真正进房都由宿主负责。
  uniygopro 把入口挂在建房页页壳右上角「加入房间 · 扫码」
  （`apps/uniygopro/lib/create_room/widgets/join_room_button.dart`）。
- 相机权限：Android `CAMERA`（同时声明
  `<uses-feature android:name="android.hardware.camera" android:required="false">`，
  无相机设备仍可安装）；iOS `NSCameraUsageDescription`。

## 窗口和路由

宿主 `AppViewport` 给决斗和预览页传入实际窗口大小及安全区。透明设置页沿用底页约束，返回首页后恢复宿主画布。

### 三套设计基准

| 安全区逻辑尺寸 | 基准画布 | 控件倍率 |
| --- | --- | --- |
| 高度小于 540 或宽度小于 960 | 844 × 390 | 1 |
| 其余宽度小于 1440 | 1180 × 820 | 1.28 |
| 其余窗口 | 1920 × 1080 | 1.65 |

`DuelStage` 取可用宽高与基准宽高之比的较小值。背景等比覆盖整屏，安全区内按层布局。

- **世界层** 每个卡位占一个世界单位，手牌宽高比为 59∶86。默认相机、手牌扇面和飞牌终点共用 `Field3DLayout`。世界视口的高度最多为宽度的 1/1.7，平板按宽度取景。超宽屏增加水平视野。兼容渲染由 `TableProjection` 复用默认相机的透视矩阵。
- **操作层** 双方 LP 靠左，阶段轨道、工具和当前操作靠右。回合轨道始终纵向排列。工具按钮保留至少 44 逻辑像素的点击区。超宽屏剩余空间充足时自动展开日志，普通窗口由按钮打开。停靠侧栏时只更新相机视口，聊天区域随软键盘收缩。
- **房间流程** 等候、猜拳、选攻、入场、换备和结算共用 `DuelRoomBackdrop`。各页依据缩放后的局部约束排版。双方席位分列左右，中央展示房间信息和操作。换备区宽度小于 760 时可切换副卡组与清单。结算宽度小于 920 时将统计并入战报，底栏固定。

支持手机横屏、平板横屏、桌面全屏和 Web。浏览器沿用横向构图，按可用空间选择上述三档，低于 480 × 270 后整体等比缩放。

## 状态和输入

- `DuelRoomTab.resolve` 依据 stage、结算、换备选择和入场进度选择一个页面。新阶段优先于上一局残留结果。入场结束、跳过和超时沿用同一消息消费闸门。
- 每个房间有独立的 Riverpod 作用域。牌面、选择窗口、合法动作、战报和协议回包复用 `packages/biz`。Flame 订阅快照并更新 3D 组件。
- `FieldScene` 将局部射线命中转成卡位，`FlatField` 使用相同的卡位键。`FieldInteraction` 检查题面序号、座位和浮层，向已有 notifier 派发动作。长按和鼠标右键用于检视。浮层和指令栏与场地分开命中。
- `FieldScore`、`FieldCommands` 和 `FieldDrawer` 订阅状态。窗口变化不重连对局。返回键与 Esc 优先处理当前弹窗、卡片、抽屉或可取消选择，最后才确认离房。

## 运行与验证

从仓库根目录进入宿主，使用设置里的 3D 渲染选项。当前依赖 `flame_3d 0.3.2`。原生 3D 需要 Impeller 和 Flutter GPU，Web 3D 需要可用的 WebGPU。先初始化图形后端，再创建游戏。实战初始化或场景加载失败会切换到同一房间的透视兼容场地，可在「决斗工具」重试 3D。调试预览依赖 3D，失败时显示原因。

```bash
cd apps/uniygopro
flutter run -d macos --enable-flutter-gpu
flutter run -d chrome
flutter test --no-pub test/duel_viewport_test.dart
cd ../../modules/duel_room3
flutter test --no-pub
```

## 星环竞技场

- `ArenaBackdrop` 在安全区外等比铺满星空。两侧晶簇随窗口比例调整显示范围。
- `ArenaComponent` 由金属台面、实体侧壁和发光夹层构成。`ArenaArt` 负责台面、卡位与中央星盘的绘制，入场和兼容渲染也使用这套图形。
- `AstralSleeve` 为暗牌、牌堆和抽牌动画复用同一张卡背纹理。手牌与场地共用相机，比分、轨道和操作区由 Flutter 在屏幕上定位。
- 「决斗工具」中的场景特效开关控制边缘粒子和战斗演出强度。开关沿用原有偏好键，切换时保留当前场景和对局状态。

## 限制

- 平面场地保留核心选择、指令与检视，省略 3D 运镜和特效。
- 指定多处放置的题面仍受共享单槽回包接口限制。
- 换备以两次点选完成原子互换，卡片筛选保留原分区和下标。

## 原生 GPU 回归

在支持 Impeller 和 Flutter GPU 的机器上，从本模块目录单独运行首帧及三档点选测试。常规测试显式模拟 GPU 初始化失败，覆盖兼容场地。

```bash
flutter test --no-pub --enable-impeller --enable-flutter-gpu --dart-define=R3_GPU_TEST=true test/duel_overlays_test.dart --plain-name 'GPU 首帧'
```

## Web 回归

用 Chrome 运行房间流程、触控与鼠标操作、弹窗和各档位的测试。

```bash
flutter test --no-pub --platform chrome test/duel_overlays_test.dart test/duel_stage_test.dart test/room_phase_pages_test.dart test/side_decking_view_test.dart test/duel_end_page_test.dart test/duel_intro_layout_test.dart test/chat_sheet_keyboard_test.dart test/qr_scan_dialog_test.dart
```

检查 WebGPU 实际渲染时，使用宿主应用的 Web 构建。进入对局后改变浏览器窗口大小，确认双手牌、阶段轨道和计时保持同步，再用鼠标打开日志、聊天及决斗工具。
