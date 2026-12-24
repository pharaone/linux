#!/bin/sh
# Install what build.sh and test.py need on Ubuntu 24.04, in the versions the
# released kernels were built with. Needs rustup and cargo.
# Usage: install-tools.sh <directory for apk-tools> <directory for LLVM>
set -eu
LLVM=23.1.8
LLVM_SHA256=d14d3b1a4aa77813d489e79ea27c9dd8f9d560f6be416ece307dffaf8e3a4c0b
RUST=1.97.0
BINDGEN=0.73.2
APK_TOOLS=3.0.8
APK_TOOLS_COMMIT=44dcdfc255c26a4e19a4a27f66a54169cce5ca72
dir=$1
llvm=$2

sudo apt-get update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get install -qy --no-install-recommends \
	bc bison build-essential cpio device-tree-compiler flex \
	gcc-aarch64-linux-gnu kmod libc6-dev-arm64-cross libelf-dev \
	libssl-dev libzstd-dev lua5.3 meson ninja-build pkg-config \
	python3 qemu-system-arm xz-utils zlib1g-dev zstd

name=LLVM-$LLVM-Linux-X64
mkdir -p "$llvm"
curl -fsSL -C - --retry 5 --retry-all-errors -o "$llvm/llvm.tar.zst" \
	"https://github.com/llvm/llvm-project/releases/download/llvmorg-$LLVM/$name.tar.zst"
echo "$LLVM_SHA256  $llvm/llvm.tar.zst" | sha256sum -c -
# Only what the kernel needs: the whole archive is several times larger
tar -C "$llvm" -I 'zstd --long=30' -xf "$llvm/llvm.tar.zst" --strip-components=1 --wildcards \
	"$name/bin/clang" "$name/bin/clang++" "$name/bin/clang-[0-9]*" \
	"$name/bin/ld.lld" "$name/bin/lld" \
	"$name/bin/llvm-ar" "$name/bin/llvm-link" "$name/bin/llvm-nm" "$name/bin/llvm-objcopy" \
	"$name/bin/llvm-objdump" "$name/bin/llvm-ranlib" "$name/bin/llvm-readelf" \
	"$name/bin/llvm-readobj" "$name/bin/llvm-strip" \
	"$name/lib/libclang.so*" "$name/lib/clang/*/include/*"
rm "$llvm/llvm.tar.zst"
"$llvm/bin/clang" --version

rustup toolchain install "$RUST" --profile minimal --component rust-src
rustup default "$RUST"
cargo install --locked --version "$BINDGEN" bindgen-cli

git clone -q --depth=1 -b "v$APK_TOOLS" https://github.com/alpinelinux/apk-tools "$dir"
[ "$(git -C "$dir" rev-parse HEAD)" = "$APK_TOOLS_COMMIT" ] || {
	echo "apk-tools v$APK_TOOLS is not the expected commit" >&2; exit 1; }
meson setup "$dir/b" "$dir" -Ddocs=disabled -Dlua=disabled -Dpython=disabled \
	-Dtests=disabled -Dhelp=disabled >/dev/null
ninja -C "$dir/b" src/apk
"$dir/b/src/apk" --version
