#!/bin/sh
# The Debian package has to hold the very files that test.py started in QEMU.
# Usage: test-deb.sh <output directory of build.sh>, after deb.sh
set -eu
out=$(cd "$1" && pwd)
pkg=$out/pkg
kver=$(cat "$pkg/usr/share/kernel/postmarketos-qcom-msm8953/kernel.release")
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
set -- "$out"/linux-image-*_arm64.deb
[ $# = 1 ] && [ -f "$1" ] || { echo "FAIL  one Debian package expected"; exit 1; }
dpkg-deb -R "$1" "$tmp"
bad=0
check() { m=$1; shift; if "$@" >&2; then echo "ok    $m"; else echo "FAIL  $m"; bad=1; fi; }
check "Debian package: same kernel" cmp "$pkg/boot/vmlinuz" "$tmp/boot/vmlinuz-$kver"
check "Debian package: same device tree" cmp "$pkg/boot/dtbs/qcom/msm8953-xiaomi-markw.dtb" \
	"$tmp/usr/lib/linux-image-$kver/qcom/msm8953-xiaomi-markw.dtb"
check "Debian package: same modules" diff -r "$pkg/usr/lib/modules/$kver" "$tmp/usr/lib/modules/$kver"
check "Debian package: scripts" sh -n "$tmp/DEBIAN/postinst"
check "Debian package: scripts name $kver" grep -q "depmod $kver" "$tmp/DEBIAN/postinst"
exit "$bad"
