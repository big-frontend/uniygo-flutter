#!/usr/bin/env bash
# ygo_voice_server → Google Cloud Run 一键部署
#
# 前置：
#   1. 安装 gcloud CLI（brew install --cask google-cloud-sdk）
#   2. gcloud auth login
#   3. export GCP_PROJECT_ID=<你的 GCP 项目 ID>
#
# 可选环境变量：
#   GCP_REGION        部署区域（默认 asia-east1，香港）
#   SERVICE_NAME      Cloud Run 服务名（默认 ygo-voice-server）
#   MAX_INSTANCES     最大实例数（默认 1：房间成员表在进程内存，多实例会导致同房间
#                     玩家互相发现不了；需要横向扩容时改用共享存储广播后再调大）
#   MIN_INSTANCES     最小实例数（默认 0，无连接时缩容到 0；怕冷启动可设为 1）
#   VOICE_SIGNAL_TOKEN            设置后 WS 必须带同值 token 查询参数
#   VOICE_STUN_URLS               逗号分隔的 STUN 地址
#   VOICE_TURN_URL / VOICE_TURN_USERNAME / VOICE_TURN_CREDENTIAL
#                                 TURN 中继配置（对称 NAT 兜底）
#   以上 VOICE_* 变量若已 export，会原样透传给 Cloud Run。
set -euo pipefail

PROJECT_ID="${GCP_PROJECT_ID:?请先 export GCP_PROJECT_ID=<GCP 项目 ID>}"
REGION="${GCP_REGION:-asia-east1}"
SERVICE="${SERVICE_NAME:-ygo-voice-server}"
MAX_INSTANCES="${MAX_INSTANCES:-1}"
MIN_INSTANCES="${MIN_INSTANCES:-0}"

echo "==> 1/4 dart_frog 生产构建（生成含 Dockerfile 的 build/）"
dart_frog build

echo "==> 2/4 启用必要的 GCP API（重复执行无副作用）"
gcloud services enable \
  run.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  --project "$PROJECT_ID"

# 只透传已设置且非空的 VOICE_* 配置；未设置的变量不覆盖 Cloud Run 上已有配置。
ENV_VARS=()
for name in \
  VOICE_SIGNAL_TOKEN \
  VOICE_STUN_URLS \
  VOICE_TURN_URL \
  VOICE_TURN_USERNAME \
  VOICE_TURN_CREDENTIAL; do
  if [[ -n "${!name:-}" ]]; then
    ENV_VARS+=("$name=${!name}")
  fi
done

echo "==> 3/4 部署到 Cloud Run（Cloud Build 用 build/Dockerfile 构建镜像）"
DEPLOY_ARGS=(
  --source .
  --region "$REGION"
  --project "$PROJECT_ID"
  --min-instances "$MIN_INSTANCES"
  --max-instances "$MAX_INSTANCES"
  # Cloud Run 请求超时上限 60 分钟，WebSocket 长连接也会按此断开；
  # 客户端断线后重新加入房间即可恢复。
  --timeout 3600s
  # 公网可访问，任何人都能建立语音信令连接；设置 VOICE_SIGNAL_TOKEN 即可加口令。
  --allow-unauthenticated
)
if (( ${#ENV_VARS[@]} > 0 )); then
  IFS=,
  DEPLOY_ARGS+=(--set-env-vars "${ENV_VARS[*]}")
  unset IFS
fi

cd build
gcloud run deploy "$SERVICE" "${DEPLOY_ARGS[@]}"

echo "==> 4/4 完成，服务地址："
gcloud run services describe "$SERVICE" \
  --region "$REGION" --project "$PROJECT_ID" \
  --format='value(status.url)'
