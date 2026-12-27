#!/bin/sh
# Read-only verification against the same original build bundle used for installation.
set -u
umask 077
HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)" || exit 1
. "$HERE/common.sh"
check_router
require_versions "$NEW_VERSION" || die "软件包版本不匹配。"
check_bundle "$HERE"
tmp="$(mktemp -d)" || die "无法创建临时校验目录。"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
payload_hash() (
  tar -xzOf "$1" ./data.tar.gz > "$tmp/data.tgz" || exit 1
  tar -xzOf "$tmp/data.tgz" "./$2" > "$tmp/payload" || exit 1
  sha256sum "$tmp/payload" | awk '{print $1}'
)
expected_main="$(payload_hash "$A" usr/sbin/uhttpd)" || die "不能读取主程序。"
expected_mod="$(payload_hash "$B" usr/lib/uhttpd_ubus.so)" || die "不能读取 ubus 模块。"
[ "${#expected_main}" = 64 ] && [ "${#expected_mod}" = 64 ] || die "载荷校验值无效。"
actual_main="$(sha256sum /usr/sbin/uhttpd | awk '{print $1}')"
actual_mod="$(sha256sum /usr/lib/uhttpd_ubus.so | awk '{print $1}')"
[ "$expected_main" = "$actual_main" ] || die "磁盘上的 uhttpd 与修复包不一致。"
[ "$expected_mod" = "$actual_mod" ] || die "磁盘上的 ubus 模块与修复包不一致。"
say "软件包版本与两个已安装文件 SHA256 一致：$NEW_VERSION"
pids="$(pidof uhttpd)" || die "文件正确，但当前 uhttpd 未运行，无法验证运行进程。"
loaded=no
for pid in $pids; do
  case "$pid" in ''|*[!0-9]*) die "无效进程号。";; esac
  running="$(sha256sum "/proc/$pid/exe" | awk '{print $1}')"
  [ "$running" = "$expected_main" ] || die "PID $pid 未运行修复后的程序。"
  if grep -Fq '/usr/lib/uhttpd_ubus.so (deleted)' "/proc/$pid/maps"; then
    die "PID $pid 仍加载已删除的旧模块，请检查服务状态。"
  fi
  if awk '$NF=="/usr/lib/uhttpd_ubus.so" {found=1} END {exit !found}' "/proc/$pid/maps"; then
    loaded=yes
  fi
  say "PID $pid 正在运行修复后的 uhttpd。"
done
[ "$loaded" = yes ] || die "版本及文件一致，但未观察到正在加载的 ubus 模块；请检查 LuCI 配置与进程。"
say "已观察到 ubus 模块加载。请在浏览器验证 LuCI 登录、系统状态及常用插件。"
say "该检查不发送漏洞利用请求，不替代实际功能或长期稳定性测试。"
