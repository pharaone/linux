#!/bin/sh
# Run on the Mac: sh prepare-mac.sh
# Downloads and checks what is needed to put Nura on the phone, in ~/markw.
# Can be stopped and started again. Does not touch the phone.
set -u
NURA=https://images.nura.eco/bpo/v26.12/qcom-msm8953/phosh/20261213-2324
NAME=20261213-2324-nura-v26.12-phosh-qcom-msm8953
OURS=https://github.com/pharaone/linux/releases/download/markw-setup-1
O=${1:-$HOME/markw}
die() { echo "STOP: $*"; exit 1; }
sum() { shasum -a 256 "$1" 2>/dev/null | cut -d' ' -f1; }
get() { # address, file, sha256
  [ "$(sum "$2")" = "$3" ] && return 0
  echo "Downloading $2"
  curl -fL --progress-bar -C - -o "$2.part" "$1/$2" || die "could not download $2. If the site no longer has it, see the guide"
  [ "$(sum "$2.part")" = "$3" ] || { rm -f "${2:?}.part"; die "$2 is damaged. Run this again"; }
  mv "$2.part" "$2"
}
if command -v xz >/dev/null; then unpack() { xz -dc "$1"; }
elif python3 -c 'import lzma' 2>/dev/null; then unpack() { python3 -c 'import lzma,shutil,sys; shutil.copyfileobj(lzma.open(sys.argv[1]), sys.stdout.buffer, 1<<20)' "$1"; }
else die "xz is missing. Install it with: brew install xz"; fi
command -v fastboot >/dev/null || die "fastboot is missing. Install it with: brew install --cask android-platform-tools"
mkdir -p "$O" && cd "$O" || die "cannot use $O"
if [ ! -f "$NAME.img" ]; then
  free=$(df -Pk . | awk 'NR==2{print $4}')
  [ "$free" -gt 5000000 ] || die "free at least 5 GB on the Mac first, there are $((free/1000000)) GB"
fi
get "$OURS" lk2nd-atmel-patched.img 1fb996073d2423a6a6f69fa7b2a4ce267057c89949d4b2bbb756adb846dbe1da
get "$NURA" "$NAME-lk2nd.img.xz" 19c31a016fb06b93111a0784b24c7759c95f75b6dcd8983d3a0458747b61d6c8
unpack "$NAME-lk2nd.img.xz" > "$NAME-lk2nd.img" || die "could not unpack $NAME-lk2nd.img.xz"
if [ ! -f "$NAME.img" ]; then
  get "$NURA" "$NAME.img.xz" 2683ad231d93584e2fa68e8a4af7b176b2ac9612028923e8ae699d59fe1e6c1e
  echo "Unpacking, this takes a minute or two"
  unpack "$NAME.img.xz" > "$NAME.img.new" && mv "$NAME.img.new" "$NAME.img" || die "could not unpack $NAME.img.xz"
fi
echo "RESULT: OK, everything is in $O"
