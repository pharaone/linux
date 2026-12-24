#!/bin/sh
# Build the markw kernel and pack it as an apk for Nura / postmarketOS.
# Usage: packaging/markw/build.sh [output directory]
# Needs: clang + lld >= 19.1.3, rustc + rust-src, bindgen, dtc, kmod, apk-tools >= 3
# LLVM selects the toolchain as in Documentation/kbuild/llvm.rst (e.g. LLVM=-23)
set -eu

here=$(cd "$(dirname "$0")" && pwd)
src=$(cd "$here/../.." && pwd)
out=${1:-$src/../out-markw}
mkdir -p "$out"
out=$(cd "$out" && pwd)
pkg="$out/pkg"

flavor=postmarketos-qcom-msm8953
ver=${PKGVER:-7.4.0}
rel=${PKGREL:-8}
jobs=${JOBS:-$(nproc)}
APK=${APK:-apk}
export ARCH=arm64 LLVM="${LLVM:-1}"

mk() { make -C "$src" O="$out/build" LOCALVERSION= "$@"; }

mkdir -p "$out/build"
cp "$here/config-7.4.0-msm8953" "$out/build/.config"
mk olddefconfig
mk -j"$jobs" Image.gz modules dtbs

rm -rf "$pkg"
mkdir -p "$pkg/boot"
mk INSTALL_MOD_PATH="$pkg/usr" INSTALL_MOD_STRIP=1 \
	INSTALL_DTBS_PATH="$pkg/boot/dtbs" modules_install dtbs_install
install -m644 "$out/build/arch/arm64/boot/Image.gz" "$pkg/boot/vmlinuz"
install -m644 "$out/build/System.map" "$pkg/boot/System.map"
install -m644 "$out/build/.config" "$pkg/boot/config"
install -Dm644 "$out/build/include/config/kernel.release" \
	"$pkg/usr/share/kernel/$flavor/kernel.release"
install -Dm644 "$here/73-markw-torch.rules" \
	"$pkg/usr/lib/udev/rules.d/73-markw-torch.rules"
rm -f "$pkg"/usr/lib/modules/*/build "$pkg"/usr/lib/modules/*/source

"$APK" mkpkg -F "$pkg" \
	-I "name:linux-$flavor" -I "version:$ver-r$rel" -I arch:aarch64 \
	-I "description:Linux for Qualcomm MSM8953 (markw, Atmel touchscreen)" \
	-I license:GPL-2.0-only -I "origin:linux-$flavor" \
	-I url:https://github.com/msm8953-mainline/linux \
	-o "$out/linux-$flavor-$ver-r$rel.apk"
echo "$out/linux-$flavor-$ver-r$rel.apk"
