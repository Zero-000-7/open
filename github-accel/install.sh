#!/bin/bash
# install.sh — 一键安装 GitHub 加速（通用版，适配任意 Mac / 任意存放路径）
# 用法：./install.sh   （脚本会自动 sudo 提权，填一次密码即可）
# 覆盖：生成指向本目录的 LaunchDaemon、清理旧 agent、移除多余 sudoers、
#       立即刷新 /etc/hosts、设置 git ghproxy 代理
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
USER_HOME=$(echo "$DIR" | sed -E 's#^(/Users/[^/]+)/.*#\1#')
USERNAME="$(basename "$USER_HOME")"
USER_UID=$(id -u "$USERNAME" 2>/dev/null || echo "501")

if [ "$(id -u)" -ne 0 ]; then
  echo "需要 root 权限，正在自举 sudo（请输一次密码）..."
  exec sudo "$0" "$@"
fi

echo "=== 1) 确保脚本可执行 ==="
chmod +x "$DIR/update.sh" "$DIR/monitor.sh"

echo "=== 2) 生成 LaunchDaemon plist（指向当前目录，自动适配路径）==="
UPDATE_PLIST="/Library/LaunchDaemons/com.user.githubhosts.plist"
MONITOR_PLIST="/Library/LaunchDaemons/com.user.githubhosts.monitor.plist"

cat > "$UPDATE_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.user.githubhosts</string>
    <key>ProgramArguments</key>
    <array>
        <string>$DIR/update.sh</string>
    </array>
    <key>StartInterval</key>
    <integer>43200</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$USER_HOME/Library/Logs/github-hosts-update.log</string>
    <key>StandardErrorPath</key>
    <string>$USER_HOME/Library/Logs/github-hosts-update.log</string>
</dict>
</plist>
PLIST

cat > "$MONITOR_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.user.githubhosts.monitor</string>
    <key>ProgramArguments</key>
    <array>
        <string>$DIR/monitor.sh</string>
    </array>
    <key>StartInterval</key>
    <integer>900</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$USER_HOME/Library/Logs/github-hosts-monitor.log</string>
    <key>StandardErrorPath</key>
    <string>$USER_HOME/Library/Logs/github-hosts-monitor.log</string>
</dict>
</plist>
PLIST

echo "=== 3) 清理旧的用户级 agent（避免重复）==="
launchctl bootout "gui/$USER_UID/com.user.githubhosts" 2>/dev/null || true
rm -f "$USER_HOME/Library/LaunchAgents/com.user.githubhosts.plist"

echo "=== 4) 安装系统级更新守护进程（每 12h + 开机刷新 GitHub IP）==="
launchctl bootout system/com.user.githubhosts 2>/dev/null || true
launchctl bootstrap system "$UPDATE_PLIST"

echo "=== 5) 安装系统级监控守护进程（每 15min 健康检查 + 自愈/回退）==="
launchctl bootout system/com.user.githubhosts.monitor 2>/dev/null || true
launchctl bootstrap system "$MONITOR_PLIST"

echo "=== 6) 移除多余 sudoers 授权（守护进程本身是 root）==="
rm -f /etc/sudoers.d/githubhosts

echo "=== 7) 立即更新一次 /etc/hosts ==="
"$DIR/update.sh"

echo "=== 8) 设置 git 代理（ghproxy，幂等）==="
sudo -u "$USERNAME" git config --global url."https://ghproxy.net/".insteadOf "https://github.com/"

echo
echo "==================== 完成 ===================="
launchctl list 2>/dev/null | grep githubhosts || true
echo "hosts 中 GitHub 条目数：$(grep -cE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' /etc/hosts)"
echo "日志：$USER_HOME/Library/Logs/github-hosts-update.log 与 github-hosts-monitor.log"
echo "本工具位于：$DIR（可整体拷贝到任意 Mac 直接复用）"
