#!/bin/sh
# Shared helpers for the specific device profile and exact firmware release.
OLD_VERSION='2025.07.06~7e64e8ba-r5'
NEW_VERSION='2026.11.05~93b05e0b-r1'
REVISION='r34055-54f94ca5b1e3'
BACKUP_ROOT='/root/uhttpd-security-backups'
die() { printf '错误：%s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
[ -f "$HERE/device-profile.sh" ] || die "缺少设备配置文件，请完整解压对应设备的编译包。"
. "$HERE/device-profile.sh"
case "$PROFILE:$BOARD:$TARGET:$ARCH" in
  ax6000:xiaomi,redmi-router-ax6000-ubootmod:mediatek/filogic:aarch64_cortex-a53|ax6:redmi,ax6-stock:qualcommax/ipq807x:aarch64_cortex-a53) ;;
  *) die "未知或不匹配的设备配置。";;
esac
need() { command -v "$1" >/dev/null 2>&1 || die "缺少命令：$1"; }
check_router() {
  [ "$(id -u)" = 0 ] || die "请通过 root SSH 登录。"
  for cmd in ubus jsonfilter opkg tar sha256sum pidof awk grep wget; do need "$cmd"; done
  board_json="$(ubus call system board)" || die "无法读取设备信息。"
  [ "$(printf '%s' "$board_json" | jsonfilter -e '@.board_name')" = "$BOARD" ] || die "设备不匹配。"
  [ "$(printf '%s' "$board_json" | jsonfilter -e '@.release.distribution')" = ImmortalWrt ] || die "不是 ImmortalWrt。"
  [ "$(printf '%s' "$board_json" | jsonfilter -e '@.release.version')" = 24.10.7 ] || die "固件版本不匹配。"
  [ "$(printf '%s' "$board_json" | jsonfilter -e '@.release.revision')" = "$REVISION" ] || die "固件提交不匹配。"
  [ "$(printf '%s' "$board_json" | jsonfilter -e '@.release.target')" = "$TARGET" ] || die "硬件平台不匹配。"
  [ "$(uname -r)" = 6.6.159 ] && [ "$(uname -m)" = aarch64 ] || die "内核或架构不匹配。"
  extra="$(opkg list-installed | awk '$1 ~ /^uhttpd-mod-/ && $1 != "uhttpd-mod-ubus" {print $1}')"
  [ -z "$extra" ] || die "检测到未包含在本次升级中的 uhttpd 模块：$extra，禁止混装。"
}
installed_version() { opkg status "$1" | awk '$1=="Version:" {print $2; exit}'; }
require_versions() { [ "$(installed_version uhttpd)" = "$1" ] && [ "$(installed_version uhttpd-mod-ubus)" = "$1" ]; }
ipk_check() (
  f="$1"; pkg="$2"; ver="$3"
  [ -f "$f" ] || exit 1
  tmp="$(mktemp -d)" || exit 1
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 1' HUP INT TERM
  tar -xzOf "$f" ./control.tar.gz > "$tmp/ctl.tgz" || exit 1
  tar -xzOf "$tmp/ctl.tgz" ./control > "$tmp/ctl" || exit 1
  [ "$(awk '$1=="Package:" {print $2}' "$tmp/ctl")" = "$pkg" ] || exit 1
  [ "$(awk '$1=="Version:" {print $2}' "$tmp/ctl")" = "$ver" ] || exit 1
  [ "$(awk '$1=="Architecture:" {print $2}' "$tmp/ctl")" = "$ARCH" ] || exit 1
)
hash_check() (
  cd "$1" || exit 1
  manifest="$2"; shift 2
  [ -f "$manifest" ] || exit 1
  for file in "$@"; do
    expected="$(awk -v f="$file" '{n=$2; sub(/^\*/, "", n); if(n==f)print $1}' "$manifest")"
    [ "$(printf %s "$expected" | wc -c | tr -d ' ')" = 64 ] || exit 1
    actual="$(sha256sum "$file" | awk '{print $1}')" || exit 1
    [ "$expected" = "$actual" ] || exit 1
  done
)
check_bundle() {
  dir="$1"
  a_name="uhttpd_${NEW_VERSION}_${ARCH}.ipk"
  b_name="uhttpd-mod-ubus_${NEW_VERSION}_${ARCH}.ipk"
  A="$dir/$a_name"; B="$dir/$b_name"
  [ "$(find "$dir" -maxdepth 1 -type f -name '*.ipk' | wc -l | tr -d ' ')" = 2 ] || die "修复目录必须且仅包含两个 IPK。"
  hash_check "$dir" SHA256SUMS "$a_name" "$b_name" || die "修复包校验失败。"
  ipk_check "$A" uhttpd "$NEW_VERSION" || die "uhttpd 元数据不匹配。"
  ipk_check "$B" uhttpd-mod-ubus "$NEW_VERSION" || die "uhttpd-mod-ubus 元数据不匹配。"
}
check_plan() {
  plan="$(opkg --noaction "$@" 2>&1)" || { printf '%s\n' "$plan" >&2; return 1; }
  printf '%s\n' "$plan"
  changed="$(printf '%s\n' "$plan" | awk '/^(Installing|Upgrading|Downgrading|Removing|Reinstalling|Configuring) / {print $2}' | sed 's/[:.]$//')"
  for pkg in $changed; do
    case "$pkg" in uhttpd|uhttpd-mod-ubus) ;; *) say "拒绝修改其他软件包：$pkg" >&2; return 1;; esac
  done
  case "$plan" in *'Collected errors:'*) return 1;; esac
}
valid_url() { case "$1" in http://*|https://*) return 0;; *) return 1;; esac; }
healthcheck() {
  pidof uhttpd >/dev/null 2>&1 || return 1
  [ -z "$1" ] || wget -q -T 12 -O /dev/null "$1"
}
backup_configs() {
  dir="$1"; mkdir -p "$dir/config" || return 1
  [ -f /etc/config/uhttpd ] || return 1
  cp -p /etc/config/uhttpd "$dir/config/uhttpd" || return 1
  for f in uhttpd.crt uhttpd.key; do
    if [ -f "/etc/$f" ]; then cp -p "/etc/$f" "$dir/config/$f" || return 1; fi
  done
  if pidof uhttpd >/dev/null 2>&1; then printf 'yes\n' > "$dir/was_running"; else printf 'no\n' > "$dir/was_running"; fi
  if /etc/init.d/uhttpd enabled; then printf 'yes\n' > "$dir/was_enabled"; else printf 'no\n' > "$dir/was_enabled"; fi
}
restore_configs() {
  dir="$1"; cp -p "$dir/config/uhttpd" /etc/config/uhttpd || return 1
  for f in uhttpd.crt uhttpd.key; do
    if [ -f "$dir/config/$f" ]; then cp -p "$dir/config/$f" "/etc/$f" || return 1; fi
  done
  return 0
}
restore_service_state() {
  dir="$1"
  case "$(cat "$dir/was_enabled")" in
    yes) /etc/init.d/uhttpd enable || return 1;; no) /etc/init.d/uhttpd disable || return 1;; *) return 1;;
  esac
  case "$(cat "$dir/was_running")" in
    yes) /etc/init.d/uhttpd restart || return 1; sleep 2; pidof uhttpd >/dev/null || return 1;;
    no) /etc/init.d/uhttpd stop || return 1;; *) return 1;;
  esac
}
check_old_backup() {
  dir="$1"
  old_a="$dir/uhttpd_${OLD_VERSION}_${ARCH}.ipk"
  old_b="$dir/uhttpd-mod-ubus_${OLD_VERSION}_${ARCH}.ipk"
  hash_check "$dir" SHA256SUMS "$(basename "$old_a")" "$(basename "$old_b")" config/uhttpd was_running was_enabled || return 1
  for f in uhttpd.crt uhttpd.key; do
    if [ -f "$dir/config/$f" ]; then hash_check "$dir" SHA256SUMS "config/$f" || return 1; fi
  done
  ipk_check "$old_a" uhttpd "$OLD_VERSION" && ipk_check "$old_b" uhttpd-mod-ubus "$OLD_VERSION"
}
rollback_from() {
  dir="$1"
  check_old_backup "$dir" || return 1
  check_plan --force-downgrade install "$old_a" "$old_b" || return 1
  /etc/init.d/uhttpd stop || true
  opkg --force-downgrade install "$old_a" "$old_b" || return 1
  restore_configs "$dir" || return 1
  restore_service_state "$dir" || return 1
  require_versions "$OLD_VERSION"
}
