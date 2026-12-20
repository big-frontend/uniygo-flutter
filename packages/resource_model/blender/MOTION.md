# 怪兽动作

CardLive 使用 `lib/resource_model.dart` 映射的 18 个 GLB。每个模型含独立骨架，可同时登场。选中底部成员卡或点模型，待召唤结束后用舞台右上角的按钮播放动作。

| 动作 | 长度 | 播放方式 |
| --- | --- | --- |
| Summon | 1.6 秒 | 没有专属演出的角色登场时播放一次 |
| Idle | 4 秒 | 循环待机，含呼吸、摆尾或拍翼 |
| Attack | 1.6 秒 | 点击「攻击」后播放一次 |
| Roar | 2.4 秒 | 六条龙可点击「咆哮」，CardLive 同步播放本地合成音效 |

## CardLive 专属召唤

在舞台添加下表角色时自动播放。舞台会按实际分配的召唤区计算落点。手动调整镜头可以退出跟拍，角色会继续完成动作。

| 角色 | Blender 和 GLB 内的动作 | CardLive 舞台演出 |
| --- | --- | --- |
| 黑魔导女孩 | `Flight`，8.4 秒 | 先从吊环中央下降 1.55 秒，再绕舞台一圈，挥杖后降落 |
| 青眼白龙 | `Breach`，8 秒 | 冲破背景屏，咆哮并喷射爆裂疾风弹，振翅飞向召唤区 |
| 黏土侠 | 成形后接 `Idle` | 4.4 秒内从泥摊向上塑形，依次显露双脚、躯干和头部 |
| 奥西里斯的天空龙 | `Breach`，11 秒 | 从左墙探头咆哮，上下两口相隔 0.3 秒各发一颗召雷弹，绕场一圈后归位 |
| 电光人 | `Walk`，1 秒循环，接 `Raise`，3 秒 | 从右侧观众席步行至召唤区，举手时闪电枪显形，发射后收枪 |

Blender 保存角色自身的骨骼动作。路径、跟拍、破墙、泥土塑形、闪电枪、弹道和声音由 `modules/cardlive/lib/src/stage/` 在运行时生成或播放。改动骨架时保留杖尖 `WandTip`、龙口 `Mouth` 和 `UpperMouth`、握枪点 `GunGrip`，这些节点决定特效位置。

## 在 Blender 中查看

打开怪兽合集后按空格播放。时间轴默认循环第 0–95 帧，24 fps。骨架默认隐藏以便观察模型，在大纲视图搜索 `Rig`，点开眼睛并选中对应骨架。在动作编辑器选择同一角色的 `模型名 · Attack` 等动作。其他动作已保存在静音的 NLA 轨道中。音效由应用播放。

查看长动作时，请把播放结束帧调到动作末尾。按 24 fps 计算，黑魔导女孩的 `Flight` 约到第 202 帧，青眼白龙和天空龙的 `Breach` 分别到第 192 和 264 帧。

元素英雄的动画放在「元素英雄合集 · 全部八位」场景，独立雕刻场景保留原状。四位裁判由舞台单独控制。

## 更新模型

从本目录运行，先用 Python 3（NumPy 和 SciPy）生成 GLB，再用 Blender 5 将权重和关键帧同步到展示场景。两个命令默认写回已有文件。手工修改生成的动作前请另存副本。

```sh
python3 build_motion.py
blender -b --factory-startup --python-exit-code 1 -P sync_motion.py
```

只更新一只角色时，前一个命令传入 GLB 文件名，后一个命令传入所属的 Blender 合集名，均省略扩展名。可先输出到临时目录预览。

```sh
python3 build_motion.py --out /tmp/cardlive-models
blender -b --factory-startup --python-exit-code 1 -P sync_motion.py -- --models /tmp/cardlive-models --out /tmp/cardlive-preview
```

如果更改了电光人的造型参数，用以下命令重建 GLB，再替换合集中的网格、贴图和骨架。此步骤还需要 Pillow。

```sh
python3 build_sparkman.py
blender -b elemental_heroes.blend --python-exit-code 1 -P build_sparkman.py
```

绑定脚本使用现有模型的材质、连通块和顶点顺序。重拓扑、合并材质或重新导出后，需要复核 `motion/` 下对应的权重分区。同步脚本核对展示网格与 GLB 的顶点位置和顺序，若不匹配会中止。
