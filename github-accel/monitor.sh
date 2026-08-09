#!/bin/bash
# github-hosts-monitor：监控 GitHub hosts 加速是否真的可用（通用版）
# 自动适配：根据脚本自身所在路径反推用户主目录
# 行为：检测 github520 源可达性 + github.com/objects 连通性（验证 hosts IP 没死）；
#       源可用→立即刷新 IP；源挂且 GitHub 不通→回退 /etc/hosts（恢复正常 DNS）；
#       恢复后自愈重启用加速；>36h 未更新则新鲜度告警。异常走桌面通知。
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_HOME=$(echo "$DIR" | sed -E 's#^(/Users/[^/]+)/.*#\1#')
USERNAME="$(basename "$USER_HOME")"

HOSTS="/etc/hosts"
SRC="https://raw.githubusercontent.com/521xueweihan/github520/main/hosts"
UPDATE_SH="$DIR/update.sh"
LOG="$USER_HOME/Library/Logs/github-hosts-monitor.log"
UPDATE_LOG="$USER_HOME/Library/Logs/github-hosts-update.log"
OWN_START="# >>> github-hosts-update START"
OWN_END="# <<< github-hosts-update END"
ROLLED_BACK_FLAG="$USER_HOME/Library/Logs/github-hosts-rolledback.flag"

ts() { date '+%Y-%m-%d %H:%M:%S'; }

notify() {
  local msg="$1"
  echo "$(ts) ALERT: $msg" >>"$LOG"
  if [ "$(whoami)" = "$USERNAME" ]; then
    osascript -e "display notification \"$msg\" with title \"GitHub 加速监控\"" 2>/dev/null || true
  else
    sudo -u "$USERNAME" osascript -e "display notification \"$msg\" with title \"GitHub 加速监控\"" 2>/dev/null || true
  fi
}

# 1) 源是否可达
SRC_DOWN=0
if ! curl -fsSL --max-time 15 "$SRC" -o /dev/null 2>/dev/null; then
  SRC_DOWN=1
  notify "github520 源不可达，暂时无法更新 IP"
fi

# 2) GitHub 是否真连通（用当前 hosts 解析；只要 TLS 能建连即算 IP 活着）
GH_OK=0
for url in "https://github.com" "https://objects.githubusercontent.com"; do
  code=$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)
  if [ -n "$code" ] && [ "$code" != "000" ]; then
    GH_OK=1
    break
  fi
done

if [ "$GH_OK" -eq 1 ]; then
  echo "$(ts) OK" >>"$LOG"
  if [ -f "$ROLLED_BACK_FLAG" ]; then
    rm -f "$ROLLED_BACK_FLAG"
    "$UPDATE_SH" >/dev/null 2>&1
    notify "GitHub 已恢复，重新启用 hosts 加速"
  fi
  LAST=$(grep "更新成功" "$UPDATE_LOG" 2>/dev/null | tail -1 | grep -oE '^[0-9-]+ [0-9:]+')
  if [ -n "$LAST" ]; then
    last_epoch=$(date -j -f '%Y-%m-%d %H:%M:%S' "$LAST" +%s 2>/dev/null || echo "")
    if [ -n "$last_epoch" ]; then
      now_epoch=$(date +%s)
      if [ $((now_epoch - last_epoch)) -gt 129600 ]; then
        notify "GitHub hosts 已超过 36h 未更新，更新守护进程可能已停止"
      fi
    fi
  fi
  exit 0
fi

# GitHub 不通
if [ "$SRC_DOWN" -eq 0 ]; then
  notify "GitHub 经 hosts 不通，尝试立即刷新 IP"
  "$UPDATE_SH" >/dev/null 2>&1
else
  notify "GitHub 不通且源不可达，已回退 /etc/hosts（恢复正常 DNS）"
  touch "$ROLLED_BACK_FLAG"
  awk -v s="$OWN_START" -v e="$OWN_END" '
    $0==s {skip=1; next}
    $0==e {skip=0; next}
    skip==0 {print}
  ' "$HOSTS" > "$HOSTS.tmp" && mv "$HOSTS.tmp" "$HOSTS"
fi
