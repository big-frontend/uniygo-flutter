# CardLive 舞台实现计划

**Goal:** 将 CardLivePage 改为允许多个独立怪兽登台、退场的共享 3D 舞台。

**Architecture:** StageController 保存稳定实例与加载状态；MonsterSceneStage 将状态同步到 flutter_scene；Flutter 控件负责选卡和成员操作。保留决斗场景的 Summon3DGame。

**Tech Stack:** Flutter、flutter_scene 0.21.1、vector_math、resource_model GLB。

- [x] `stage/stage_controller.dart`：添加稳定 ID、单卡唯一实例、选择、移除、清空、加载状态和重试；在 `test/src/stage_controller_test.dart` 验证重复添加去重和过期加载回调丢弃。
- [x] `stage/monster_scene_stage.dart`：创建共享场景，缓存 GLB 模板并 clone，按包围盒归一化，网格排布、相机适配、登台退场过渡；加载完成检查 ID，失败提供重试。
- [x] `stage/monster_library.dart`、`stage/stage_roster.dart`：卡片库和成员列表；接入已有资源路径、禁用缺失模型项，成员可选中并单独退出。
- [x] `card_live_page.dart`：舞台优先的宽窄布局、空状态、清空、镜头复位、缩放与旋转提示；提供测试舞台替身入口。
- [x] `test/src/card_live_page_test.dart`：验证卡片预览、独立添加多个卡片、单独退场、清空和窄屏无溢出。
- [x] 运行 `flutter test`（cardlive）、`flutter analyze`（修改文件），通过独立 debug 入口 `apps/debug/lib/main_cardlive.dart` 在 macOS 实际运行并观察模型。

## 验证结果

- cardlive 全部 38 项测试通过；修改的 Dart 文件静态分析通过。
- macOS / Metal 原生构建和渲染成功，7 个资源模型均达到 ready 状态。
- 更新后以状态层和交互测试验证同卡去重、退场后重加、清空和过期加载结果丢弃。
- 已检查三怪兽同台截图，调整 GLB 朝向、网格包围盒、镜头距离和深色舞台地面。
- 当前缺少 GLB 的卡片明确标注“模型待加入”；未运行其他平台的原生渲染验证。

- 增加演播厅布景、可滚动卡片栏、卡图预览及独立添加按钮。
- 原生检查模型射线拾取（采样区域有 72 个命中点）与镜头平滑特写（收敛距离约 4.6）；拖动移动镜头，支持围绕英雄垂直平面 360° 轨道；滚轮控制远近。

- 新增轨道几何测试：完整 360° 逐度验证轨道半径、up 向量长度及其与视线的正交性；滚轮正负方向与缩放边界验证通过。

- [x] 四位主角使用独立 Blender GLB，背向总览镜头、面向怪兽，评委席移至台口之外的低地面。
- [x] 成功登台播放召唤光环、光柱、粒子与音效；默认循环播放《熱き決闘者たち》官方在线试听，支持静音、本地音乐和离线氛围音。
- [x] 舞台按可用尺寸固定 7 列 × 6 排，共 42 席，成员使用稳定站位；添加、移除不改变台面、布景或总览镜头取景范围。满员时在卡库和预览入口显示提示。
- [x] 初始与复位统一斜向机位；预留底部成员栏空间，首次添加不改变舞台视口。固定站位、空位复用、满员操作和视口不变均有测试覆盖。

- [x] 修正默认机位过远：表演区取景代替完整会场包围盒，降低俯视角并拉近；新增构图距离、站位覆盖台面及成员间距回归测试。
- [x] 会场视觉升级为海军蓝、香槟金与冰蓝；补齐双层椭圆吊环、吸音吊顶与侧墙、三重屏幕门框、暗色拼缝台面、金色台阶和有过道灯的软垫观众席。重复座椅实例化渲染，macOS 检查 14 只怪兽同台和召唤效果。

- Android 着色器缓存修复：原 APK 的 flutter_scene 着色器仅包含 Metal。最终采用依赖自带的构建 hook：删除应用级额外 hook、清理 flutter_scene 生成目录与 hook 缓存、清理应用构建缓存后完整编译 Android ARM64。Manifest 中保留原有 Flutter GPU/Impeller 配置。切换目标平台后需确保着色器重新按目标生成。

- PJJ110 / Android 16 / Vulkan 真机集成测试通过：舞台初始化、四位评委 GLB、含骨骼动画的电子龙均加载成功，截图步骤执行成功。测试命令：`cd apps/uniygopro && flutter test integration_test/cardlive_gpu_test.dart -d <device-id>`。
