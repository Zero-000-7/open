#!/bin/bash
# github-hosts-update：用 github520 列表更新 /etc/hosts 中的 GitHub 条目（通用版）
# 自动适配：根据脚本自身所在路径反推用户主目录，不写死任何用户名/路径
# 非 root 时自动 sudo 自举；只替换自身维护的标记块，不动 /etc/hosts 其它内容
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_HOME=$(echo "$DIR" | sed -E 's#^(/Users/[^/]+)/.*#\1#')

HOSTS="/etc/hosts"
URL="https://raw.githubusercontent.com/521xueweihan/github520/main/hosts"
SRC_MARK_START="# GitHub520 Host Start"
SRC_MARK_END="# GitHub520 Host End"
OWN_MARK_START="# >>> github-hosts-update START"
OWN_MARK_END="# <<< github-hosts-update END"
LOG="$USER_HOME/Library/Logs/github-hosts-update.log"

if [ "$(id -u)" -ne 0 ]; then
  exec sudo "$0" "$@"
fi

TMP=$(mktemp)
TMP_NEW=$(mktemp)
cleanup() { rm -f "$TMP" "$TMP_NEW"; }
trap cleanup EXIT

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"; }

if ! curl -fsSL --max-time 30 "$URL" -o "$TMP"; then
  log "下载失败，跳过本次更新"
  exit 1
fi

BLOCK=$(awk -v s="$SRC_MARK_START" -v e="$SRC_MARK_END" '
  $0==s {f=1; next}
  $0==e {f=0; next}
  f {print}
' "$TMP")

if [ -z "$BLOCK" ]; then
  log "未从列表解析到条目，跳过"
  exit 1
fi

awk -v s="$OWN_MARK_START" -v e="$OWN_MARK_END" '
  $0==s {skip=1; next}
  $0==e {skip=0; next}
  skip==0 {print}
' "$HOSTS" > "$TMP_NEW"

{
  echo "$OWN_MARK_START"
  echo "# 由 github-hosts-update 自动维护（源：github520），请勿手动修改此块"
  echo "$BLOCK"
  echo "$OWN_MARK_END"
} >> "$TMP_NEW"

cp "$TMP_NEW" "$HOSTS"
COUNT=$(printf '%s\n' "$BLOCK" | grep -c . || true)
log "更新成功，共 $COUNT 条"
