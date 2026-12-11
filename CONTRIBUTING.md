# 协作约定：需求如何跟着版本迭代

本文档约定需求（Issue）、版本（Milestone）、代码（PR）和发布（Release）四者的关系。
目标：任意一个版本都能回答「做了哪些需求、哪些顺延了、每条需求对应哪个 PR」。

## 一、层级结构

| 对象 | 载体 | 说明 |
| --- | --- | --- |
| 产品总览 | `#4 uniygo 客户端需求总览`（`type:epic`） | 唯一顶层，索引全部子需求 |
| 子需求 | 各独立 Issue（`type:requirement`） | 按模板写，含验收标准、字段口径、非功能指标、埋点字典 |
| 版本 | Milestone，如 `v1.3.0` | 子需求打上里程碑 = 进入该版本 |
| 代码 | PR | 标题写 `Closes #N`，合并即自动关闭需求 |

## 二、开发流程

1. 从里程碑里挑一条 open 需求，确认验收标准（Issue 的 5.4.1 节）。
2. 建分支开发，PR 标题或正文写 `Closes #N`（`N` 为需求编号）。
3. PR 合并后，对应 Issue 自动关闭，里程碑进度条自动前进。
4. 状态标签：`status:needs-review`（待评审）→ `status:in-progress`（开发中）→ 合并后移除。

## 三、发布流程

`beta-release.yml` 与 `prod-release.yml` 均支持可选输入 `milestone`：

- 填写时（如 `v1.3.0`），发布步骤从该里程碑拉取**已关闭的需求**，自动生成
  `## 本版本完成的需求` 表格写入 Release Notes；`deploy-mkdocs.yml` 读取 Release body，
  版本列表页会自动展示这张表。
- 留空时回退到 Repo Variable `RELEASE_MILESTONE`，仍为空则 beta 用手动填写的
  `release_notes` / commit message，prod 用 GitHub 自动生成的 notes。
- beta 是同一里程碑的中间态，不单独建里程碑；prod 发布后里程碑标记 Complete。

建议把 `RELEASE_MILESTONE` 设为当前开发版本号，这样两个 workflow 都不用手填参数。

## 四、发版后的顺延

正式版本发布后，把未完成需求移到下一版本：

```bash
# 先创建下一个里程碑
gh api -X POST repos/electrolyteJ/uniygo-flutter/milestones -f title='v1.4.0'

# 再顺延（--close-source 可选，用于关闭旧里程碑）
tools/rollover_milestone.sh v1.3.0 v1.4.0 --close-source
```

脚本只搬运仍 open 的 issue，跳过 PR；完成后把 `RELEASE_MILESTONE` 更新为新版本。

## 五、写新需求

按 `.github/ISSUE_TEMPLATE/requirement.md` 建 Issue。必填章节：

- 5.4.1 验收标准（Given/When/Then，覆盖主流程与关键异常）
- 5.4.2 字段口径与数据来源（无法确认的数值标「建议值，待评审」）
- 5.4.3 非功能需求（性能 / 可靠性 / 兼容阈值）
- 5.6 埋点字段字典（事件名 / 触发时机 / 属性类型，不采集敏感信息）

开头标注归属：`> 总览：[#4 uniygo 客户端需求总览](...)`，并按优先级和模块打标签。
