#!/usr/bin/env bash
# 需求顺延：把源里程碑中仍未完成的 issue 批量移到目标里程碑。
#
# 用法：
#   tools/rollover_milestone.sh v1.3.0 v1.4.0
#   tools/rollover_milestone.sh v1.3.0 v1.4.0 --close-source
#
# 依赖：gh CLI（已登录）、jq。
# 典型时机：正式版本发布后。先建好目标里程碑，再跑本脚本，
# 最后把 Repo Variable RELEASE_MILESTONE 更新为目标版本名。

set -euo pipefail

REPO="${GH_REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
SRC="${1:-}"
DST="${2:-}"
CLOSE_SRC="${3:-}"

if [ -z "$SRC" ] || [ -z "$DST" ]; then
  echo "用法: $0 <源里程碑> <目标里程碑> [--close-source]" >&2
  exit 1
fi

# 按标题解析里程碑编号；返回空表示不存在。
resolve() {
  gh api "repos/${REPO}/milestones?state=all&per_page=100" \
    | jq -r --arg t "$1" '.[] | select(.title == $t) | .number' | head -1
}

SRC_NUM=$(resolve "$SRC")
DST_NUM=$(resolve "$DST")

if [ -z "$SRC_NUM" ]; then
  echo "错误：源里程碑 '${SRC}' 不存在。" >&2
  exit 1
fi
if [ -z "$DST_NUM" ]; then
  echo "错误：目标里程碑 '${DST}' 不存在。请先创建：" >&2
  echo "  gh api -X POST repos/${REPO}/milestones -f title='${DST}'" >&2
  exit 1
fi

# issues API 会把 PR 也当 issue 返回，必须排除。
OPEN_ISSUES=$(gh api "repos/${REPO}/issues?milestone=${SRC_NUM}&state=open&per_page=100" \
  --jq '[.[] | select(.pull_request == null) | {number, title}]')
COUNT=$(printf '%s' "$OPEN_ISSUES" | jq 'length')

if [ "$COUNT" -eq 0 ]; then
  echo "里程碑 '${SRC}' 没有未完成的需求，无需顺延。"
else
  echo "从 '${SRC}' 顺延 ${COUNT} 条需求到 '${DST}'："
  printf '%s' "$OPEN_ISSUES" | jq -r '.[] | "  #\(.number) \(.title)"'
  printf '%s' "$OPEN_ISSUES" | jq -r '.[].number' | while read -r n; do
    gh api -X PATCH "repos/${REPO}/issues/${n}" -f milestone="${DST_NUM}" >/dev/null
    echo "  #${n} → ${DST} OK"
  done
fi

if [ "$CLOSE_SRC" = "--close-source" ]; then
  gh api -X PATCH "repos/${REPO}/milestones/${SRC_NUM}" -f state=closed >/dev/null
  echo "里程碑 '${SRC}' 已关闭。"
fi

echo "完成。记得把 Repo Variable RELEASE_MILESTONE 更新为 '${DST}'。"
