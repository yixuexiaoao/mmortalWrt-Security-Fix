#!/bin/sh
# Run from independent SSH, never from LuCI's web terminal.
set -u
umask 077
HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)" || exit 1
. "$HERE/common.sh"
usage() { say "用法：sh install.sh --check | --apply [本机 LuCI URL] [旧 IPK 目录]"; }
mode="${1:---check}"
url="${2:-}"
old_dir="${3:-}"
case "$mode" in --check|--apply) ;; *) usage; exit 2;; esac
[ "$#" -le 3 ] || { usage; exit 2; }
[ -z "$url" ] || valid_url "$url" || die "请填写完整 http:// 或 https:// 管理地址。"
check_router
require_versions "$OLD_VERSION" || die "当前两个 uhttpd 软件包不是预期原版 $OLD_VERSION。"
check_bundle "$HERE"
check_plan install "$A" "$B" || die "opkg 预演失败或有额外依赖变更。"
if [ -n "$url" ] && pidof uhttpd >/dev/null 2>&1; then healthcheck "$url" || die "安装前网页访问检测失败，请核对网址。"; fi
if [ "$mode" = --check ]; then
  say "校验和预演通过，没有安装软件包。准备回滚包后使用 --apply，务必保持独立 SSH 连接。"
  exit 0
fi
mkdir -p "$BACKUP_ROOT" || die "不能创建持久备份目录。"
chmod 700 "$BACKUP_ROOT" || die "不能保护备份目录。"
BACKUP="$(mktemp -d "$BACKUP_ROOT/backup-$(date +%Y%m%d-%H%M%S)-XXXXXX")" || die "不能创建备份。"
say "备份目录：$BACKUP"
if [ -n "$old_dir" ]; then
  cp "$old_dir/uhttpd_${OLD_VERSION}_${ARCH}.ipk" "$BACKUP/" || die "缺少原始 uhttpd IPK。"
  cp "$old_dir/uhttpd-mod-ubus_${OLD_VERSION}_${ARCH}.ipk" "$BACKUP/" || die "缺少原始模块 IPK。"
else
  (cd "$BACKUP" && opkg download uhttpd uhttpd-mod-ubus) || die "无法下载原版 IPK；没有可用回滚包，不执行升级。"
fi
backup_configs "$BACKUP" || die "备份配置或服务状态失败。"
(
  cd "$BACKUP" || exit 1
  sha256sum -- *.ipk config/* was_running was_enabled > SHA256SUMS
) || die "计算备份校验值失败。"
check_old_backup "$BACKUP" || die "原版 IPK 版本不匹配或备份损坏；不执行升级。"
say "原始软件包及配置已备份。现在升级两个组件，中途 LuCI 可能暂时断开。"
if opkg install "$A" "$B" &&
   require_versions "$NEW_VERSION" &&
   restore_configs "$BACKUP" &&
   restore_service_state "$BACKUP" &&
   { [ "$(cat "$BACKUP/was_running")" = no ] || healthcheck "$url"; }; then
  say "已安装：$NEW_VERSION"
  say "原版备份：$BACKUP"
  if [ "$(cat "$BACKUP/was_running")" = no ]; then
    say "原服务处于停止状态，已保持停止；未验证实际网页访问。"
  elif [ -z "$url" ]; then
    say "进程检查通过；仍需在浏览器验证 LuCI 登录及 OpenClash 页面。"
  else
    say "进程和指定 URL 检查通过；请在浏览器验证 LuCI 登录及 OpenClash 页面。"
  fi
  say "回滚：sh $HERE/rollback.sh --apply $BACKUP"
  exit 0
fi
say "升级/健康检查失败，尝试自动恢复原版……" >&2
if rollback_from "$BACKUP"; then
  say "已恢复原版 $OLD_VERSION；请通过浏览器检查。"
else
  say "自动回滚失败！保持 SSH 登录，备份位于 $BACKUP；不要重启或强制安装其他软件包。" >&2
fi
exit 1
