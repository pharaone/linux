#!/bin/sh
# Install what build.sh and test.py need on Ubuntu 24.04, in the versions the
# released kernels were built with. Needs rustup and cargo.
set -eu
RUST=1.97.0
BINDGEN=0.73.2
APK_TOOLS=3.0.8
APK_TOOLS_COMMIT=44dcdfc255c26a4e19a4a27f66a54169cce5ca72
dir=$1

sudo apt-get update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get install -qy --no-install-recommends \
	bc bison build-essential clang-20 cpio device-tree-compiler flex \
	gcc-aarch64-linux-gnu kmod libc6-dev-arm64-cross libclang-20-dev libelf-dev \
	libssl-dev libzstd-dev lld-20 llvm-20 lua5.3 meson ninja-build pkg-config \
	python3 qemu-system-arm xz-utils zlib1g-dev zstd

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
