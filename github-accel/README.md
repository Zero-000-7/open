# GitHub 加速工具（macOS 通用版）

纯 `bash + curl + awk + launchd` 实现，**无编译二进制**，Intel / Apple Silicon 通吃，
可整体拷贝到任意 Mac、任意目录下直接复用（脚本自动根据自己所在路径反推用户主目录，
不写死任何用户名）。

## 它做什么
- **git 加速**：把 `https://github.com/...` 走 `ghproxy.net` 镜像（clone / pull / push 变快）。
- **浏览器加速**：把 `github.com` 等域名映射到 github520 社区维护的优质 IP，写进 `/etc/hosts`
  （无需 CA 证书，HTTPS 仍用 GitHub 真证书，头像 / release 下载都能修）。
- **自动更新**：系统级守护进程每 12 小时（及开机）刷新一次 IP。
- **健康检查 + 自愈**：每 15 分钟检测源可达性与 GitHub 连通性；IP 失效立即刷新，
  源挂且不通则自动回退 `/etc/hosts`（恢复正常 DNS），恢复后自动重新启用；异常弹桌面通知。

## 安装（只需一次，填一次密码）
```bash
cd "<本文件夹路径>"
./install.sh
```
脚本会自动 `sudo` 提权，完成：装两个系统级守护进程、立即刷新 hosts、设 git 代理。
之后全自动，无需再管。

## 验证
```bash
sudo launchctl list | grep githubhosts      # 应看到 update + monitor 两条
cat ~/Library/Logs/github-hosts-update.log  # 看更新记录
```

## 卸载
```bash
sudo launchctl bootout system/com.user.githubhosts
sudo launchctl bootout system/com.user.githubhosts.monitor
sudo rm /Library/LaunchDaemons/com.user.githubhosts.plist \
        /Library/LaunchDaemons/com.user.githubhosts.monitor.plist
sudo rm -f /etc/sudoers.d/githubhosts
# 清掉 hosts 里的维护块：
sudo sed -i.bak '/# >>> github-hosts-update START/,/# <<< github-hosts-update END/d' /etc/hosts
# 关掉 git 代理（可选）：
git config --global --unset url."https://ghproxy.net/".insteadOf
```

## 文件说明
- `update.sh`     —— 抓取 github520 列表、增量更新 `/etc/hosts` 维护块（幂等）
- `monitor.sh`    —— 健康检查、告警、回退/自愈
- `install.sh`    —— 一键安装（动态生成 plist，指向本目录）
- `README.md`     —— 本文件

## 兼容性
- 需要 macOS 10.10+（`launchctl bootstrap` 命令）。现代 Mac 均满足。
- 安装需管理员密码（sudo）。
- 依赖系统自带：`bash` / `curl` / `awk` / `osascript` / `launchctl`，无需额外安装。
