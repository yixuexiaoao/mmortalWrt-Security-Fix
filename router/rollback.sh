#!/bin/sh
set -u
umask 077
HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)" || exit 1
. "$HERE/common.sh"
[ "$#" -eq 2 ] || die "用法：sh rollback.sh --check|--apply /root/uhttpd-security-backups/backup-..."
mode="$1"; backup="$2"
case "$mode" in --check|--apply) ;; *) die "必须使用 --check 或 --apply。";; esac
check_router
case "$backup" in "$BACKUP_ROOT"/backup-*) ;; *) die "请指定安装脚本生成的原版备份目录。";; esac
check_old_backup "$backup" || die "原版备份缺失或校验失败。"
check_plan --force-downgrade install "$old_a" "$old_b" || die "回滚预演失败。"
if [ "$mode" = --check ]; then say "备份和回滚预演通过；没有变更。"; exit 0; fi
rollback_from "$backup" || die "回滚失败，请保持 SSH 登录并检查 opkg 日志。"
say "原版 $OLD_VERSION 已恢复；配置和服务状态已恢复，请验证 LuCI。"
say "注意：原版仍有已知高危漏洞，请限制 LuCI 访问。"
