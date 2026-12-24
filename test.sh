#!/bin/sh
# Runs the installer in a fresh Alpine container for the phone's processor, with
# the real packages from the release and Nura's servers. What only the phone has
# is made up here: the device tree, /boot, the private file. Run by GitHub.
set -eu
fail() { echo "FAILED: $*"; exit 1; }
cp /src/keys/*.pub /etc/apk/keys/
sed -i '1i https://mirror.nura.eco/postmarketos/v26.12' /etc/apk/repositories
printf 'ID="nura"\nVERSION_ID="v26.12"\nPRETTY_NAME="Nura v26.12"\n' > /etc/os-release
apk update -q
apk add -q libcamera libcamera-tools
mkdir -p /boot/extlinux "/usr/lib/modules/$(uname -r)"
echo test > /boot/initramfs; echo test > /boot/extlinux/extlinux.conf
printf 'xiaomi,markw\0qcom,msm8953\0' > /tmp/dt
adduser -D user
W=$(mktemp -d); echo "test only" > "$W/s5k3l8.yaml"; echo nmap > "$W/world"; echo "ssh-ed25519 TEST" > "$W/authorized_keys"
tar czf /home/user/markw-private.tar.gz -C "$W" .
run() { DT=/tmp/dt SUDO_USER=user sh /src/install.sh "$@"; }

run | tee /tmp/log
# There is no systemd in the container, so the GPS part has to complain
[ "$(grep -c NOTE: /tmp/log)" = 1 ] && grep -q "NOTE: the GPS part" /tmp/log || fail "unexpected notes"
grep -q "^RESULT: installed" /tmp/log || fail "not installed"
apk list -I 2>/dev/null | grep -E '^(linux-postm|libcamera|nmap|ffmpeg-[0-9])'
grep -q '^linux-postmarketos-qcom-msm8953><' /etc/apk/world || fail "the kernel is not held"
! grep -q '^libcamera.*[=<>~]' /etc/apk/world || fail "the camera packages are held at one version"
grep -qx "ssh-ed25519 TEST" /home/user/.ssh/authorized_keys || fail "no SSH key"
[ "$(stat -c %U /home/user/.ssh/authorized_keys)" = user ] || fail "wrong owner"
cmp /src/files/ov5670.yaml /etc/libcamera/ipa/softisp/ov5670.yaml || fail "front colours"
cmp "$W/s5k3l8.yaml" /etc/libcamera/ipa/softisp/s5k3l8.yaml || fail "rear colours"
tar tzf /home/user/kernel-before.tgz | grep -q boot/initramfs || fail "no copy of the old kernel"
if ldd /usr/bin/cam 2>&1 | grep -i "not found\|error"; then fail "missing libraries"; fi

echo "== again"
run | tee /tmp/log
grep -q "already installed" /tmp/log || fail "installed twice"
[ "$(wc -l < /home/user/.ssh/authorized_keys)" = 1 ] || fail "SSH key added twice"
echo "TEST OK"
