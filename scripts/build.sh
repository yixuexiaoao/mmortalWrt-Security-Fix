#!/usr/bin/env bash
set -Eeuo pipefail
umask 022
export LC_ALL=C
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$ROOT/.build"
DIST="$ROOT/dist"
RELEASE=24.10.7
REVISION=r34055-54f94ca5b1e3
BASE_COMMIT=4d0b5cb709a111add123018c7ce4941997e78fec
OLD_SOURCE=7e64e8bad2415cec0a6d9770ec379db54273c7a7
FIX_SOURCE=93b05e0b65d91c23c5aa8fdde378df1f174ec71d
FIX_DATE=2026-11-05
FIX_HASH=8305c6d4c63aa3c8f6471c55256a378dd9ee3b2898e0b3c096540ba4ec23f2db
FIX_VERSION='2026.11.05~93b05e0b-r1'
profile="${1:-ax6000}"
[[ "$#" -le 1 ]] || { echo "Usage: bash scripts/build.sh [ax6000|ax6]" >&2; exit 2; }
case "$profile" in ax6000|ax6) ;; *) echo "Unsupported profile: $profile" >&2; exit 2;; esac
source "$ROOT/router/profiles/$profile.sh"
[[ "$PROFILE" == "$profile" && "$ARCH" == aarch64_cortex-a53 ]] || exit 1

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
trap 'printf "Build stopped at line %s; no artifact should be installed.\n" "$LINENO" >&2' ERR
[[ "$(uname -s)" == Linux && "$(uname -m)" == x86_64 ]] || fail "Use x86_64 Linux (GitHub Actions ubuntu-22.04 or WSL2 x86_64)."
[[ "$(id -u)" != 0 ]] || fail "Run SDK build as a normal user, not root."
[[ ! -e "$WORK" && ! -e "$DIST" ]] || fail "Use a clean checkout or remove .build and dist after reviewing prior logs."
mkdir -p "$WORK" "$DIST"
cd "$WORK"

fetch() { curl --fail --show-error --silent --location --proto '=https' --proto-redir '=https' --retry 3 --connect-timeout 20 --max-time 900 "$1" -o "$2"; }
# Never guess an SDK filename. Read and verify the release checksum index.
official="https://downloads.immortalwrt.org/releases/$RELEASE/targets/$TARGET"
mirror="https://mirrors.vsean.net/openwrt/releases/$RELEASE/targets/$TARGET"
# The official index is authoritative. Use the user's known mirror for bytes
# only if the official checksum index is available.
fetch "$official/sha256sums" sha256sums || fail "Official SHA256 index unavailable; try again later (no unverified fallback)."
python3 "$ROOT/scripts/select_sdk.py" sha256sums --target "$TARGET" > sdk.txt
read -r sdk_hash sdk_file < sdk.txt
echo "SDK: $sdk_file, SHA256: $sdk_hash"
if ! fetch "$official/$sdk_file" "$sdk_file"; then
  fetch "$mirror/$sdk_file" "$sdk_file" || fail "SDK download failed."
fi
printf '%s  %s\n' "$sdk_hash" "$sdk_file" | sha256sum -c -
# Also check version.buildinfo against the authoritative index, when listed.
if grep -Eq '[[:space:]]\*?version\.buildinfo$' sha256sums; then
  fetch "$official/version.buildinfo" version.buildinfo
  python3 "$ROOT/scripts/select_sdk.py" sha256sums --target "$TARGET" --buildinfo > buildinfo.sha256
  sha256sum -c buildinfo.sha256
  grep -Fq "$REVISION" version.buildinfo || fail "Release version.buildinfo is not the expected router revision."
fi
tar -I zstd -xf "$sdk_file"
SDK="${sdk_file%.tar.zst}"
[[ -d "$SDK" && -x "$SDK/scripts/feeds" ]] || fail "Unexpected SDK archive layout."
cd "$SDK"
# Pin the release tag's exact commit, not the moving 24.10 branch.
cat > feeds.conf <<FEEDS
src-git-full base https://github.com/immortalwrt/immortalwrt.git^$BASE_COMMIT
FEEDS
./scripts/feeds update base
[[ "$(git -C feeds/base rev-parse HEAD)" == "$BASE_COMMIT" ]] || fail "Base feed is not the pinned release commit."
./scripts/feeds install -p base uhttpd
P=feeds/base/package/network/services/uhttpd
[[ -f "$P/Makefile" && -d "$P/patches" ]] || fail "Expected release package layout missing."
# Keep old 24.10 package configuration, init scripts and dependency recipe.
grep -Fxq "PKG_SOURCE_VERSION:=$OLD_SOURCE" "$P/Makefile" || fail "Unexpected original uhttpd source."
grep -Fxq "PKG_RELEASE:=5" "$P/Makefile" || fail "Unexpected original uhttpd package release."
# Original 17 release patches are rebased commits. Verify their actual
# added/deleted lines against explicit upstream mappings and confirm each
# upstream commit is an ancestor of the fixed source before removing them.
git clone --quiet https://github.com/openwrt/uhttpd.git "$WORK/uhttpd-upstream"
git -C "$WORK/uhttpd-upstream" cat-file -e "$FIX_SOURCE^{commit}"
git -C "$WORK/uhttpd-upstream" merge-base --is-ancestor "$OLD_SOURCE" "$FIX_SOURCE" || fail "Fixed source is not descended from old source."
python3 "$ROOT/scripts/verify_backports.py" "$WORK/uhttpd-upstream" "$P/patches" "$ROOT/scripts/backports.map" "$FIX_SOURCE"
patch_count=17
mkdir "$WORK/original-patches"
cp -a "$P/patches/." "$WORK/original-patches/"
rm -rf "$P/patches"
# The mirror hash is taken from ImmortalWrt's official 25.12 source recipe.
# Rebuild this source under the 24.10.7 SDK; do NOT use any 25.12 APK binary.
python3 - "$P/Makefile" "$FIX_SOURCE" "$FIX_DATE" "$FIX_HASH" <<'PY'
import pathlib, re, sys
p=pathlib.Path(sys.argv[1])
s=p.read_text()
for key,val in {
  'PKG_SOURCE_VERSION':sys.argv[2],
  'PKG_SOURCE_DATE':sys.argv[3],
  'PKG_MIRROR_HASH':sys.argv[4],
  'PKG_RELEASE':'1',
}.items():
    s,n=re.subn(r'^'+key+r':=.*$', key+':='+val, s, flags=re.M)
    if n!=1: raise SystemExit(f'Unexpected recipe field {key}')
p.write_text(s)
PY
# Disable bulk builds and enable only the two relevant packages.
touch .config
sed -i -E '/^(# )?CONFIG_(ALL|ALL_NONSHARED|ALL_KMODS|PACKAGE_uhttpd|PACKAGE_uhttpd-mod-ubus|PACKAGE_uhttpd-mod-lua|PACKAGE_uhttpd-mod-ucode)(=| is not set)/d' .config
cat >> .config <<'CONFIG'
# CONFIG_ALL is not set
# CONFIG_ALL_NONSHARED is not set
# CONFIG_ALL_KMODS is not set
CONFIG_PACKAGE_uhttpd=m
CONFIG_PACKAGE_uhttpd-mod-ubus=m
# CONFIG_PACKAGE_uhttpd-mod-lua is not set
# CONFIG_PACKAGE_uhttpd-mod-ucode is not set
CONFIG
make defconfig
grep -Eq '^CONFIG_PACKAGE_uhttpd=(m|y)$' .config
grep -Eq '^CONFIG_PACKAGE_uhttpd-mod-ubus=(m|y)$' .config
# Build dependencies selected by the release SDK; no force-depends, no mixed feeds.
make package/feeds/base/uhttpd/compile -j2 V=s

for pkg in uhttpd uhttpd-mod-ubus; do
  mapfile -t hits < <(find bin -type f -name "${pkg}_${FIX_VERSION}_${ARCH}.ipk")
  [[ "${#hits[@]}" -eq 1 ]] || fail "Expected exactly one $pkg IPK; found ${#hits[@]}."
  cp "${hits[0]}" "$DIST/"
done
python3 "$ROOT/scripts/verify_ipks.py" "$DIST" | tee "$DIST/verified-packages.txt"
cp "$ROOT"/router/*.sh "$DIST/"
cp "$ROOT/router/profiles/$profile.sh" "$DIST/device-profile.sh"
cp "$ROOT/INSTALL.md" "$DIST/"
cat > "$DIST/build-info.txt" <<INFO
Project-Version: 1.1.0
Firmware-Revision: $REVISION
SDK-Filename: $sdk_file
SDK-SHA256: $sdk_hash
Base-Commit: $BASE_COMMIT
Original-Source: $OLD_SOURCE
Fixed-Source: $FIX_SOURCE
Source-Mirror-Hash: $FIX_HASH
Package-Version: $FIX_VERSION
Target: $TARGET
Board: $BOARD
Profile: $PROFILE
Architecture: $ARCH
Original-patches-verified-by-diff-and-upstream-ancestry: $patch_count
Build-UTC: $(date -u +%FT%TZ)
Validation: package metadata and AArch64 ELF; no router runtime test
INFO
cd "$DIST"
sha256sum -- *.ipk > SHA256SUMS
sha256sum -c SHA256SUMS
echo "Success. Upload dist/; read INSTALL.md before installing."
