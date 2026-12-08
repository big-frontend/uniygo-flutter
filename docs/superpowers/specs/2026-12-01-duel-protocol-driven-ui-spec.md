# 决斗主视觉 REV.05 · 协议驱动 UI 规格

> 设计稿：https://ardot.tencent.com/file/744179416852082?node_id=239%3A1
> 画板：`582:1` 主视觉 / `582:384` 区域矩阵 / `582:509` 动效时间轴
> 依据：`packages/biz/lib/duel/field/duel_message_router.dart::_dispatchServerMessage`
> 原则：**所有 UI 与动效必须能追到一条真实的 `MSG_*` / `STOC_*` 消息或其派生的状态事件；不新增独立动画协议。**

## 1. 设计系统基线

| Token | 值 | 用途 |
|---|---|---|
| `--bg` | `#03060c` | 画布底 |
| `--panel` | `#07111b` / `#0a1622` | 侧栏与卡片底 |
| `--cyan` | `#22e6ff` | 我方 / 主操作 / 卡位 |
| `--magenta` | `#ff2e88` | 对方 / 魔陷区 |
| `--violet` | `#a35bff` | 额外卡组 / 浏览器 |
| `--acid` | `#d7ff3e` | 选中 / 确认 / 阶段条 |
| `--gold` | `#ffc857` | 场地卡 / 除外 / 日志 |
| `--text` | `#eafcff` / `#a9c9d8` | 正文 / 次要文字（深色底对比度 ≥ 7:1） |
| 字体 | Orbitron（英文标题）/ JetBrains Mono（协议码）/ Noto Sans SC（中文） | 中文注释禁用 JetBrains Mono，会缺字 |
| 间距 | 8pt 基准，卡片间距 10px，栏间距 6px | 触摸目标 ≥ 44px；移动端仅点击，无 Hover 唯一路径 |

## 2. 三栏布局（1600×900）

| 区域 | 几何 | 组件 | 协议落点 |
|---|---|---|---|
| 左 | `x 0..216` | `CardDetailPanel`（210px） | 本地点击读取 `fieldCards[fieldCardKey(controller, zone, sequence)]`；`MSG_UPDATE_CARD` → `applyUpdateCard`；`MSG_CONFIRM_CARDS` 单张 → `showFloatPreview` |
| 中 | `x 216..1280` | 3D 决斗场 + 浮层状态带 + 扇形手牌 | `MSG_NEW_PHASE` / `MSG_SELECT_*` / `MSG_MOVE` / `MSG_DRAW` |
| 右 | `x 1280..1600` | 上 `ZoneBrowser` / 下 `DuelLogDrawer`（320px） | `getZoneCodes(slotId)`；`_boardN.addLog(...)` |

右侧日志**固定常驻**、非模态、面板外点击穿透，点击「收进侧边栏」走 `AnimatedSlide`；浏览器与日志共用右栏，同一时刻一层为主。

## 3. 32 卡位矩阵（`packages/duelink/lib/src/constants.dart`）

| 区域 | 数量 | CardZone | sequence | 点击行为 | 数据字段 |
|---|---|---|---|---|---|
| 主怪兽区 MZONE | 10 (5×2) | `0x04` | 0–4 | 卡片检查器 | `fieldCards[...]` |
| 额外怪兽区 EMZ | 2（共享） | `0x04` | 5 / 6 | 卡片检查器；召唤优先 EMZ2 | `MSG_SELECT_PLACE` + `pendingPlaceCardCode` |
| 魔陷区 SZONE | 10 (5×2) | `0x08` | 0–4 | 卡片检查器（里侧仅占位） | `POS_FACEUP` 判定 |
| 场地区 FZONE | 2 (1×2) | `0x100` → `0x08` | 5 | 卡片检查器 | `_normalizeFieldZone` / `_normalizeFieldSequence` |
| 主卡组 DECK | 2 | `0x01` | — | 不展开，LIFO 卡堆 + 顶卡 | `selfDeck` / `opponentDeck` |
| 额外卡组 EXTRA | 2 | `0x40` | — | 多卡片浏览器 | `getZoneCodes(self\|opp_extra)` |
| 墓地 GRAVE | 2 | `0x10` | — | 多卡片浏览器 | `getZoneCodes(self\|opp_grave)` |
| 除外区 REMOVED | 2 | `0x20` | — | 多卡片浏览器 | `getZoneCodes(self\|opp_removed)` |
| 手牌 HAND | 扇形 6 张 | `0x02` | — | 我方→检查器；对方仅张数 | `selfHand` / `opponentHand(List.filled(0))` |

合计 `10+2+10+2+2+2+2+2 = 32`。**除外区同样可浏览**，代码里 `getZoneCodes` 与 `openZoneBrowser('self_removed' / 'opp_removed')` 已支持，属于接口自带能力。

朝向规则沿用 REV.03：怪兽区可竖（攻击）/ 横（守备），其余一律竖放；卡组位为 5 层 LIFO 卡堆，顶卡 24×46 @844 基准。

## 4. 面板交互契约

- **单张 vs 多张**：卡片检查器只显示**一张**卡的卡名 / 卡图 / 属性 / ATK-DEF / 效果；多卡片浏览器负责**多张**卡的网格。点击我方手牌、双方怪兽区、双方魔陷区、双方场地卡、以及浏览器/确认面板里的卡，都进检查器。
- **权限**：墓地 / 场地 / 表侧怪兽 / 我方手牌可读卡名与效果；对方手牌、里侧卡、额外卡组仅返回张数（`MSG_CONFIRM_EXTRATOP` 授权除外）。
- **移动端**：仅点击，不依赖 Hover、右键或 ESC；详情面板不提供翻面、攻守切换、顶部卡分页。
- **确认展示**：`MSG_CONFIRM_CARDS 31` / `DECKTOP 30` / `EXTRATOP 42` → `skipPanel==1` 仅高亮；单张走浮动预览，多张走确认面板；归属按 `card.controller` 判定，不按 `msg.player`。

## 5. 动效映射（9 类，全部有协议来源）

| # | 动效 | 触发消息 | 状态事件（真实字段） | 时长 | 音效 |
|---|---|---|---|---|---|
| 01 | 阶段过场：右→左滑入 / 停 1s / 继续左滑出 | `MSG_NEW_PHASE 41` | `setPhaseFromStream(phase, phaseLabel)` | 300 / 1000 / 300 ms | `playNewPhase` |
| 02 | A→B 送墓 | `MSG_MOVE 50`, `to.location & GRAVE` | `CardMoveEvent(code, from*, to*)` | 240 ms 抛物线 → 顶卡高亮 | `playCardDestroy` |
| 03 | A→B 入手 | `MSG_DRAW 90` / `MSG_MOVE to HAND` | `DrawAnimationEvent(codes, player, turnCount, revealCard)` | 320 ms 卡组→扇形位 | `playCardDraw` |
| 04 | A→B 回卡组 | `MSG_MOVE 50`, `to DECK` | `CardMoveEvent` | 260 ms 逆向收束 | `playCardDestroy` |
| 05 | A→B 回额外 | `MSG_MOVE 50`, `to EXTRA` | `CardMoveEvent` | 260 ms → EXTRA 顶卡 | `playCardDestroy` |
| 06 | 连锁顺序标记 CL-1 / CL-2 | `MSG_CHAINING 70` / `CHAINED 71`(`chainIndex`) / `SOLVING 72` / `END 74` | `setChainSealed(true/false)` | 徽标 240 ms；`CHAIN_END` 复位应答权 | `playChain` / `playChainEnd` |
| 07 | 攻击玩家 / 怪兽 | `MSG_ATTACK 110` → `BATTLE 111` → `DAMAGE 91` / `LP_UPDATE 94` | `handleAttack` / `handleBattle` / `handleLpUpdate` | 冲刺 180 + 命中冲击 220 ms + LP 滚动 | `playAttack` / `playBattle` / `playDamage` |
| 08 | 开场 5 张飞入 | `MSG_START 4` → `MSG_DRAW 90 count=5` | `DrawAnimationEvent(codes[5])` | 5 张 × 80 ms 阶梯 = 400 ms | `playDuelStart` / `playCardDraw` |
| 09 | 手牌 / 主卡组切洗 | `MSG_SHUFFLE_HAND 33` / `DECK 32` / `EXTRA 39` | `handShuffleTick` / `deckShuffleTick` / `extraShuffleTick` | 扇形重排 320 / 卡堆抖动 280 ms | `playShuffleDeck`（仅主卡组） |

**关键约束**：02/04/05 与「非卡组来源→手牌」共用**同一个** `MSG_MOVE` + `CardMoveEvent`，由 `to.location` 分派终点、`from` 给起点，不设计四套独立动画协议。03（卡组→手牌）走 `DrawAnimationEvent` 独立管线 —— `applyMove` 明确注释「抽卡不重复生成 CardMoveEvent」；对方卡组→手牌用 `codes=[0]` 隐私占位。

## 6. MessagePump 硬约束（不可设计绕过）

- `STOC_TIME_LIMIT` 直通，不进节奏泵；`MSG_START` 先 `pump.clear()` 再入队；`MSG_WIN` 入队留痕 `_hasPendingWin`。
- `silent`（观战 `jumpToCurrent`）与 `flushPendingMessages()`：终态直出 `0ms` + `_sound.suppress`，**不播鬼魂动画**。
- `_consumptionGated`：入场演出（Seamless Loading ≈2.7s）压住消费，状态照写但音效与画面等落地后才放。
- 动效**只呈现，不产生对局事实**；状态由 `duelField` / `selectWindow` / `cardConfirm` / `fieldOverlay` 四个 Notifier 持有。
- `MSG_NEW_PHASE` 只呈现，阶段合法性由 `MSG_SELECT_IDLE_CMD 11` / `MSG_SELECT_BATTLE_CMD 10` 驱动，不做本地推断。
- `MSG_CARD_TARGET 96` 当前仅日志，不驱动 UI 高亮；`MSG_WIN` 仅 `didWin==true` 播胜利音效。
- `MSG_HINT(selectMessage)` 在 `MSG_SELECT_*` 之前下发，缓存提示文案与 `pendingPlaceCardCode`；`MSG_RETRY 1` 重开被拒的选择窗。

## 7. 实现边界

- 不新增消息类型、不新增独立动画协议、不在 UI 层推断阶段合法性。
- 点击行为是本地 UI，但**数据必须来自上述状态**；不得为动画伪造卡码或区域。
- 旧 `239:87`（844×390）标记为 REV.04 归档，不再是实现基准；现行基准为 `582:1`（1600×900）。
- 可访问性：正文/次要文字对比度 ≥ 7:1（`#eafcff` / `#a9c9d8` on `#03060c`）；交互目标 ≥ 44px；动效遵循系统减弱动态偏好时降级为 0ms 终态。

---

## 8. REV.06 · 浮层堆叠模型（2026-12-01 追加）

用户要求：**卡片检查器、多卡片浏览器、决斗日志、提示、弹窗全部是浮层，盖在决斗场地之上；浏览器盖在日志之上；提示与弹窗互相覆盖且屏幕居中。**

REV.05 的三栏是平面分区（左 216 / 中 1064 / 右 320），不满足「盖在上面」。REV.06 把 `582:1` 改成 **L0 全屏场地 + L0~L5 独立图层**，Ardot 中的**插入顺序即 z-order**，每层是可单独隐藏/编辑的 FRAME（1600×900，`fills:[]`，内含该层 SVG 几何 + 该层 TEXT，坐标为画布绝对坐标）。

### 8.1 层级栈

| 层 | 内容 | 几何 / 位置 | 协议来源 | 覆盖与关闭 |
|---|---|---|---|---|
| **L0** | 全屏 3D 决斗场：32 卡位 + 玩家信息 + 扇形手牌 + HUD | 透视梯形 `YT=104 / YB=742`，`XL_B=150 / XR_B=1450`；手牌扇形 pivot `(800,1240)` RAD 440 | `MSG_START 4` / `MSG_DRAW 90` / `MSG_MOVE 50` | 始终存在；被上层浮层部分遮挡 |
| **L1** | 决斗日志（右侧常驻） | `x=1330, y=96, 250×580` | `_boardN.addLog(...)`，各 case 内联 | 点击收进侧边栏 `AnimatedSlide`；被 L2 覆盖 |
| **L2** | 多卡片浏览器 | `x=1240, y=176, 320×520`，**不透明** | 点击双方墓地 / 额外 / 除外 → `getZoneCodes(slotId)`；`MSG_UPDATE_DATA` / `MSG_RELOAD_FIELD` 供数 | **压在 L1 主体上**，日志顶部 ~80px 与右缘 ~40px 露出；关闭后日志原样恢复，不重建组件 |
| **L3** | 卡片检查器（单卡详情） | `x=16, y=96, 236×700` | 点击任一张可查看的卡 → `fieldCards[key]` → `CardDetailPanel` | 点击空白 / ESC 关闭；可反复切换卡片 |
| **L4-SCRIM** | 模态遮罩 | 全屏 `#020610` @ 0.28 | L4 任一浮层激活时显 | L4a 与 L4b **全部关闭**后才撤销 |
| **L4a** | 阶段提示 PHASE BANNER | `500,386,600×88`，中心 **(800,430)** | `MSG_NEW_PHASE 41` | 300ms 右→左滑入 / 1000ms 停留 / 300ms 左滑出；不阻塞选择 |
| **L4b** | 确认 / 多选弹窗 | `600,326,400×208`，中心 **(800,430)** | `MSG_SELECT_*` / `MSG_CONFIRM_*` / `MSG_HINT` | **与 L4a 同层同中心，互相覆盖，后触发者置顶** |
| **L5** | FX 动画层 | 跨全屏虚线箭头 / 飞行卡影 / CHAIN 徽标 | `MSG_MOVE → CardMoveEvent`；`MSG_DRAW → DrawAnimationEvent`；`MSG_CHAIN_SOLVING 72` / `END 74` | **置顶，不被任何浮层遮挡** |

### 8.2 三条硬规则

1. **BROWSER > LOG**：L2 与 L1 同处右侧，L2 不透明浮层直接压住 L1 主体。日志仍常驻，只是被暂时覆盖；不能因为打开浏览器就销毁日志组件，否则 `addLog` 的历史会丢。
2. **TIP ≡ DIALOG**：提示与弹窗同属 L4、共享屏幕中心 `(800,430)`，Z 序由**触发顺序**决定而非固定优先级。遮罩压暗 L0~L3，两者都关闭后才撤销。阶段提示是过场动画不是模态，不应阻塞选择应答。
3. **FX ON TOP**：A→B 卡片飞行、连锁顺序标记、攻击特效必须盖在所有浮层之上；否则卡片飞到检查器/浏览器边缘会被裁掉。`MSG_DRAW` 的抽卡动画是唯一不走 `CardMoveEvent` 的例外。

### 8.3 与实现代码的对齐点

- 检查器 210px → 设计用 236px 外壳（含 12px 投影 + 描边），内容区仍按 `CardDetailPanel` 210px 理解。
- 日志 320px → 设计用 250px 可见宽度，因为要与 L2 重叠表达层级；`DuelLogDrawer` 的 `AnimatedSlide` 收起行为不变。
- 所有浮层的显隐**由状态驱动**，不是本地 UI 自造：`duelField` / `selectWindow` / `cardConfirm` / `fieldOverlay` 四个 Notifier 仍持有事实，动画只呈现。
- L0 的 32 卡位编码不变：MZONE `0x04` seq0-4 ×2=10、EMZ seq5/6 共享=2、SZONE `0x08` seq0-4=10、FZONE `0x100`→SZONE seq5=2、DECK `0x01`×2、EXTRA `0x40`×2、GRAVE `0x10`×2、REMOVED `0x20`×2。

### 8.4 Ardot 落地

- `582:1` 原 62 个子节点（1 几何 + 61 TEXT）全部删除，保留 frame id，改名 `REV.06 · 01 主视觉`。
- 新增 8 个图层 FRAME：`582:644`(L0) / `582:899`(L1) / `582:926`(L2) / `582:980`(L3) / `582:1049`(L4b) 等，按 L0→L5 顺序插入。
- 新增 `582:1118`「04 浮层层级 / OVERLAY STACK」1400×1000 @ `(0,4100)`：6 层错位堆叠图 + 6×5 契约表 + 3 张规则卡 + MessagePump 硬约束。
- 总览板 `239:139` 索引升到 REV.06（`553:348` / `575:58` / `575:60`）。
- 现行基准仍为 `582:1`（1600×900）；`239:87`（844×390）保持 REV.04 归档。

---

## 9. REV.07 · 场地网格重排与点击热区归位（2026-12-01 ~ 12-02）

用户要求：**「展示卡片检查器 / 多卡片浏览器」的触发源是决斗场地上的区域，不是面板里的按钮**；此前场地区域排布混乱、不如 `239:87`（844×390 横版）清晰，需按给定的 5 行网格重排。

### 9.1 5 行 × 3 列净场地（唯一现行布局）

| 行 | 左列 | 中列 | 右列 |
|---|---|---|---|
| **R1** | 对方卡组 `DECK` | 对方魔陷区 5→1 `SZONE seq0-4` | 对方额外卡组 `EXTRA` |
| **R2** | 对方墓地 `GRAVE` | 对方怪兽区 5→1 `MZONE seq0-4` | 对方场地卡 `FZONE→SZONE seq5` |
| **R3** | 对方除外 `REMOVED` | 额外怪兽区 ×2（双方共享 `MZONE seq5/6`） | 我方除外 `REMOVED` |
| **R4** | 我方场地卡 `FZONE→SZONE seq5` | 我方怪兽区 1→5 `MZONE seq0-4` | 我方墓地 `GRAVE` |
| **R5** | 我方额外卡组 `EXTRA` | 我方魔陷区 1→5 `SZONE seq0-4` | 我方卡组 `DECK` |

合计仍是 **32 卡位**（10 主怪兽 + 2 额外怪兽 + 10 魔陷 + 2 场地 + 2 额外卡组 + 2 墓地 + 2 主卡组 + 2 除外），协议层 `CardZone` / `sequence` 编码完全不变 —— 本次只改**空间排布与触发方式**，不改数据契约。

- 净场地画板**不叠加透视斜线**，保持网格绝对清晰；3D 氛围由 `582:1` 主视觉的 L0 层承担。
- 怪兽区可横（守备）/ 竖（攻击），其余卡位一律竖放；卡组位为 LIFO 卡堆 + 顶卡；墓地 / 额外显示最新顶卡。

### 9.2 交互契约：触发源在场地

| 触发 | 落点 | 实现字段 |
|---|---|---|
| 点击场地上的**单张卡 / 我方手牌** | L3 卡片检查器显示单卡详情 | `fieldCards[fieldCardKey(ctrl,zone,seq)]` → `CardDetailPanel` |
| 点击场上的**卡堆**（墓地 / 额外 / 除外） | L2 多卡片浏览器显示全部卡 | `getZoneCodes(slotId)` → `ZoneBrowser`（`self_removed` 已支持） |
| 点击场地槽位 | 直接响应协议选择，不经面板按钮 | `MSG_SELECT_PLACE` / `pendingPlaceCardCode` / `placeTarget` 高亮 |
| 阶段提示 / 确认弹窗 | L4，屏幕中心 `(800,430)` 互覆盖 | `MSG_NEW_PHASE` / `MSG_SELECT_*` / `MSG_CONFIRM_*` |

**面板内一律不放「打开检测器 / 打开浏览器」之类的入口按钮或 chip**，面板只呈现点击结果。这与 REV.06 的浮层模型不冲突：面板仍是浮层，只是触发点回到了场地。

### 9.3 Ardot 落地

- `582:1`「01 主视觉」按 5 行 × 3 列重画 L0，保留 L0~L5 浮层堆叠。
- `582:1118`「04 浮层层级」同步 REV.07，明确「触发源在场地，面板只展示结果」。
- 新增 `582:2115`「05 净场地布局 / FIELD GRID + 点击热区」1600×1000 @ `(0,5200)`：5 行网格 + 每格 TAP 角标 + 底部交互契约两栏。
- 总览板 `239:139` 收尾：标题 / 页脚统一 REV.07、补齐「现行 5 张 · CURRENT BOARDS」索引、清理记录补 REV.06/07；修复第 13 条「卡片朝向」被父容器裁切并与标题重叠的问题（移到左列第 7 行）。
- `582:384`（02 区域矩阵）与 `582:509`（03 动效时间轴）标注「REV.05 建立 · REV.07 沿用」—— 内容是协议映射，与布局无关，继续有效。
- `239:87` 保持 REV.04 归档；现行基准为 `582:1` + `582:2115`。

### 9.4 验收

6 张 Ardot 截图（总览 / 01 主视觉 / 05 净场地 / 04 浮层 / 02 区域矩阵 / 03 时间轴）确认：5 行 × 3 列清晰、无多余透视斜线、面板内无入口按钮、L2 覆盖 L1、L4 居中互覆盖、表格无行位错位、总览板无裁切或压字。`capture_layout` 仅剩背景矩形与文字的正常层叠提示。

### 9.5 历史稿清理（2026-12-02）

用户要求「去掉旧的帧」，确认范围为：**删除全部 6 个历史归档画板 + 对应 6 个编号标签，保留总览板与现行 5 张**。

删除清单（均为 `239:1` 页面顶层节点）：

| 类型 | 节点 |
|---|---|
| 历史画板 | `239:87`（REV.04 横版 844×390）、`245:11`（卡片检视）、`245:1035`（手牌扇形）、`250:373`（连锁交互）、`250:862`（卡片选择）、`250:124`（消息/阶段/动效令牌） |
| 编号标签 | `575:52` ~ `575:57`（位于上述画板上方 30px，y=770 / 1490） |

删除前核对坐标：历史画板集中在 y=800 / y=1520，现行 5 张在 y≥2900，无交叠；12 个节点 `visible:true` 且彼此独立，删除不会牵连现行稿。

顶层结构由 19 个节点精简为 **6 个**：`239:139` 总览板 + `582:1` / `582:384` / `582:509` / `582:1118` / `582:2115` 现行 5 张。

**总览板同步**（否则索引会指向已删除的画板）：

- `553:347` 改名「版本演进 / CHANGELOG」，7 行归档清单改为 REV.04→REV.07 版本演进 + 现行基准说明，行宽统一 630（顺带消掉原先 45% 留白告警）。
- `553:348` 标题「7 归档 + 5 现行」→「0 归档 + 5 现行」；`575:58` 改述现行画板坐标与已删除的历史稿。
- `553:349` 改名「清理记录 / 现行索引」，标题改「REV.04 清理记录（6 帧）」；`575:59` / `575:60` / `588:7` 补本轮删除记录。
- `239:87` 原先作为「布局优于 REV.05」的对照基准，REV.07 已按 5 行网格重做并验收，故一并退场；对照信息改由总览板变更记录承载。

验收：`fetch_editor_state` 确认顶层只剩 6 个节点；`capture_layout(239:139)` 仅剩背景矩形与文字的正常层叠提示；总览板截图放大核对，左栏淡蓝注释 2 行、右栏荧光绿清理记录 1 行均完整到句尾，无截断、无压字。

