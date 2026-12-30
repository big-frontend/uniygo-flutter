# ygo_resource_server

YGO 资源服务（Dart Frog）：统一提供 **卡组 deck / 卡包 pack / 卡片 card** 的
查询与上传。纯 Dart，零 Flutter 依赖，独立于 Flutter workspace。

原 `servers/ygo_deck_server` 的卡组能力已整体并入本服务（`/decks` 与
`/api/mdpro3` 兼容层行为不变）。

## 当前状态

| 资源 | 查询 | 上传 | 状态 |
|---|---|---|---|
| 卡组 deck | ✅ `/decks` | ✅ `/decks`、`/api/mdpro3/sync/single` | 已上线 |
| 卡包 pack | ✅ `/packs`、`/packs/:id`、`/packs/by-card/:code` | — | 只读查询已上线 |
| 卡片 card | — | — | 待接入 |

## 端点

### 卡包（数据来自 packages/resource_pack_mycard 子模块）

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /packs | 卡包列表，query：`keyword` / `page`（默认 1）/ `size`（默认 20，上限 100） |
| GET | /packs/:id | 卡包详情，含卡片明细（id 需 URL 编码；不存在 404） |
| GET | /packs/by-card/:code | 收录该卡号（passcode）的卡包记录，按发行日期倒序 |

服务端仅做 HTTP 适配，解析与查询全部在 `packages/resource_pack_mycard`
（`MycardPackRepository`，纯 Dart，客户端可复用）：

- 卡包实体来自 `pack/*.ydk` 卡表：`{发行日期} {卡包编号}.ydk` 与
  `{年份}-misc.ydk`，共 422 个；`id` = 文件名去掉 `.ydk`（如
  `2024-01-27 LEDE`、`2005-misc`）。同编号不同日期是两个卡包（如 `JF13` 两天各一个）。
- 卡包名、每张卡的卡位号/稀有度、按卡反查来自 `pack.db.sql`
  （14,206 行，SQL 的 `''` 转义已还原）；无 SQL 记录的旧包名回退为卡包编号，
  `misc` 包的 `setCode`/`rarity` 为空。
- 首次请求时整体读入内存并建索引（约 160ms / 1.6MB SQL），之后纯内存查询；
  数据只读，无上传端点。

`GET /packs` 响应（摘要不含 `cards`，按 `releaseDate` 倒序）：

```json
{
  "packs": [
    {
      "id": "2024-01-27 LEDE",
      "code": "LEDE",
      "name": "レガシー・オブ・デストラクション [LEGACY OF DESTRUCTION]",
      "releaseDate": "2024-01-27",
      "cardCount": 80
    }
  ],
  "page": 1,
  "size": 20,
  "total": 422
}
```

`GET /packs/:id` 在摘要基础上加 `cards`：
`[{"code": 2333466, "setCode": "LEDE-JP001", "rarity": "UR,QCSE"}, ...]`。

`GET /packs/by-card/:code` 返回
`{"cardCode": 2333466, "total": 1, "packs": [{"packId": "2024-01-27 LEDE",
"setCode": "LEDE-JP001", "packName": "...", "rarity": "UR,QCSE",
"releaseDate": "2024-01-27"}]}`；`packId` 仅在该次发行能对上 `pack/` 卡表时给出。

### 卡组（对应 packages/resource_deck_mycard 的 IDeckService）

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /decks | 卡组列表 |
| POST | /decks | 保存卡组（body=卡组 JSON，deckName 为 key） |
| GET | /decks/:key | 卡组详情（不存在 404） |
| PUT | /decks/:key | 保存卡组（路径 key 为权威名） |
| DELETE | /decks/:key | 删除（不存在 404） |
| GET | /decks/:key/ydk | 导出 YDK（text/plain） |
| POST | /decks/:key/ydk | 导入 YDK 纯文本并保存，返回卡组 JSON |

卡组 JSON 与 packages/resource_data DeckInfo 结构一致；存储文件
（data/decks/{deckName}.json）与 resource_deck_mycard DeckService.saveDeck 的
写入格式完全一致，本地 ↔ 云端可直接互通。

### MDPro3 卡组广场兼容层（`/api/mdpro3/*`）

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | /api/mdpro3/deck/list | 广场列表（page/size/keyWord/sortLike/contributor） |
| GET | /api/mdpro3/deck/:id | 卡组详情；`:id=deckId` 生成新 ID |
| POST | /api/mdpro3/deck/like/:id | 点赞（计数存 data/deck_meta.json） |
| POST | /api/mdpro3/sync/single | 上传/发布卡组 |
| DELETE | /api/mdpro3/sync/single?deckId= | 删除云端卡组 |

`GET /` 返回服务名与按资源分组的端点清单。

## 目录结构

```
routes/
  index.dart                服务自述
  decks/                    卡组 REST (/decks)
  packs/                    卡包查询 (/packs、/packs/:id、/packs/by-card/:code)
  api/mdpro3/               MDPro3 卡组广场兼容层
lib/
  http_utils.dart           统一 success/error JSON、路由参数解码
  models/deck_dto.dart      DeckDto（对齐 DeckInfo）
  services/deck_store.dart  卡组文件存储 + YDK 导入导出
  services/meta_store.dart  点赞/贡献者 sidecar
data/
  decks/                    卡组存储（DECK_DATA_DIR 可覆盖）
  deck_meta.json            卡组市场元数据
```

卡包模型与仓库在 `packages/resource_pack_mycard/lib/src/`：
`pack.dart`（MycardPack / MycardPackCard / MycardCardPack）、
`pack_repository.dart`（MycardPackRepository，读子模块
`vendor/ygopro-card-list`）。数据是 git 子模块，首次检出需
`git submodule update --init packages/resource_pack_mycard/vendor/ygopro-card-list`。

## 运行

```bash
dart_frog dev                                  # 开发（默认 8080）
dart_frog build && dart build/bin/server.dart  # 生产（PORT 环境变量）
DECK_DATA_DIR=/path/to/decks dart_frog dev     # 覆盖卡组存储目录（默认 data/decks）
PACK_DATA_DIR=/path/to/ygopro-card-list dart_frog dev  # 覆盖卡包数据目录
dart test                                      # 测试
```

卡包数据目录解析顺序：环境变量 `PACK_DATA_DIR` →（服务目录下）
`../../packages/resource_pack_mycard/vendor/ygopro-card-list` →（仓库根目录下）
`packages/resource_pack_mycard/vendor/ygopro-card-list` → `vendor/ygopro-card-list`。
都找不到时卡包端点返回 503，其余端点不受影响。

## 部署到 Cloud Run

```bash
# 前置：brew install --cask google-cloud-sdk && gcloud auth login
export GCP_PROJECT_ID=<你的 GCP 项目 ID>
./deploy_cloud_run.sh                     # 临时存储（演示可用，实例回收数据丢失）
DECK_BUCKET=<你的 GCS bucket> ./deploy_cloud_run.sh   # 挂载 bucket 持久化数据
```

脚本流程：`dart_frog build`（生成含 Dockerfile 的 build/，并把 path 依赖
resource_pack_mycard 拷进 `build/.dart_frog_path_dependencies/`）→ 在生成的
Dockerfile 运行阶段补 `COPY` 把 `vendor/ygopro-card-list` 打进镜像
（`/app/vendor/ygopro-card-list`）并写 `ENV PACK_DATA_DIR` → 启用
run/cloudbuild/artifactregistry API → `gcloud run deploy --source .`。

注意事项：
- **持久化**：Cloud Run 容器文件系统是临时的，不挂 `DECK_BUCKET`（GCS FUSE 卷）
  数据会随实例回收丢失；挂载后数据落在 bucket 的 `*.json` 对象里。
- **卡包数据**：只读，随镜像分发；上游子模块更新后重新执行部署脚本即可。
- **鉴权**：脚本默认 `--allow-unauthenticated`（公网可读写）。本服务当前无鉴权，
  公网部署前请评估风险：收紧 IAM（去掉该参数）或先给服务加 token 中间件。
- **区域**：默认 `asia-east1`（香港），用 `GCP_REGION` 覆盖。
- 服务监听 `PORT` 环境变量（默认 8080），与 Cloud Run 注入的端口天然兼容。
