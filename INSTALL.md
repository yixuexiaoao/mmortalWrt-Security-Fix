# 安装、验证与回滚

**仅限** ImmortalWrt 24.10.7 r34055-54f94ca5b1e3、内核 6.6.159 的红米 AX6000 U-Boot 布局或 Redmi AX6 stock 布局。两者必须使用各自的 artifact，不得混用。请确保物理接触路由器、有线连接和独立 SSH 会话；不要用 LuCI 网页终端执行。

## 1. 备份

推荐在 LuCI 中先下载整机配置备份，以及确认可通过 U-Boot 恢复。脚本还会在路由器本地备份原版 uhttpd IPK、配置和 TLS 私钥（不得外传）。

确认两个原版 IPK 可从当前软件源下载：
```sh
mkdir -p /tmp/uhttpd-old
cd /tmp/uhttpd-old
opkg download uhttpd uhttpd-mod-ubus
ls -l
```
必须是 `2025.07.06~7e64e8ba-r5` 版本。将原版 IPK 下载到电脑备用。

## 2. 上传成功编译的 artifact

下载与设备完全对应的 GitHub Actions artifact（AX6000 或 AX6），解压后将其全部文件上传至路由器，例如 `/tmp/uhttpd-fix`，保持独立目录，不要混入其他 IPK。
```sh
cd /tmp/uhttpd-fix
sh install.sh --check
```
预检仅验证设备、包、校验值及 opkg 预演，不执行软件包安装。旧版 v1.0.1 的 AX6000 已修复用户无需重复安装。若预检报错请停止，不要使用 --force-depends 或 --force-architecture。

## 3. 执行修复

```sh
sh install.sh --apply "" /tmp/uhttpd-old
```

如果没有手动准备旧 IPK，可用 `sh install.sh --apply`，脚本会尝试从当前软件源下载原版，无法下载则拒绝升级。

可选填写本机、可从路由器直接访问的 LuCI URL 做额外 HTTP 检查（请替换为实际地址，勿填写公网或第三方地址）：
```sh
sh install.sh --apply 'http://路由器地址/cgi-bin/luci/' /tmp/uhttpd-old
```
HTTPS 自签名证书可能使 wget 预检失败；如无可靠 URL，可留空并手动验证。未启动的 uhttpd 保持停止。请不要中断 SSH，也不要断电。

## 4. 验证

在安装时使用的同一个 v1.1.0 修复包目录中运行只读校验：

```sh
sh verify.sh
```

脚本验证包版本、实际文件 SHA256、运行进程以及 ubus 模块加载情况。不要使用不同版本或不同设备 artifact 验证已安装的文件。若已用 v1.0.1 修复 AX6000，只需继续手动检查：

```sh
opkg status uhttpd uhttpd-mod-ubus
pidof uhttpd
logread | grep -i uhttpd | tail -n 30
```
遇到 `resolve_conffiles` 提示时，opkg 会保留原配置并另存新配置为 `/etc/config/uhttpd-opkg`；脚本会恢复原配置。这不等同于升级失败。

两个软件包均应显示 `2026.11.05~93b05e0b-r1`。浏览器登录 LuCI，确认系统页面、OpenClash、ZeroTier、DNS 和转发功能正常。服务未运行时，进程验证不适用；仅从可信网络恢复使用。

## 5. 回滚

安装时会打印原版备份路径。使用实际路径：
```sh
sh rollback.sh --check /root/uhttpd-security-backups/backup-实际目录
sh rollback.sh --apply /root/uhttpd-security-backups/backup-实际目录
```
脚本使用合法的 opkg 降级选项恢复两个原版包，并恢复配置和原服务状态。若安装阶段检测到异常，会尝试自动回滚。自动回滚不能涵盖断电、SSH/固件崩溃等全部故障；保持物理恢复能力。回滚后原版仍有高危漏洞，请限制 LuCI 访问。

## 限制

不重刷固件，不修改防火墙或网络配置，不自动更新其他软件包。若已经安装其他 uhttpd 模块、版本或设备不匹配，脚本将拒绝执行。若未能生成 artifact，或预检失败，请提交完整日志；不要下载其他发行版的 IPK/ APK 代替。
