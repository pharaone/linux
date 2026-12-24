#!/bin/sh
# Puts the changes for the Xiaomi Redmi 4 Prime (markw, Atmel touchscreen) on a
# fresh Nura 26.12. Run on the phone, more than once if needed:
#   sudo sh install.sh          install everything
#   sh install.sh check         only say what is there, changes nothing
#   sh install.sh download      only download the packages and check them
set -u
RELEASES=https://github.com/pharaone/linux/releases/download
D=$(cd "$(dirname "$0")" && pwd) || exit 1
IPA=/etc/libcamera/ipa/softisp
LOOK=/etc/profile.d/zz-gtk-renderer.sh
KERNEL=7.4.0-r8; CAMERA=99990.8.0-r103
DT=${DT:-/proc/device-tree/compatible}   # another one only in test.sh
MODE=${1:-install}
U=${SUDO_USER:-$(id -un)}; [ "$U" != root ] || U=user
H=$(awk -F: -v u="$U" '$1==u{print $6}' /etc/passwd)
C=${TMPDIR:-/tmp}/markw-packages-$(id -u)
die() { echo "STOP: $*"; exit 1; }
problems=0; warn() { echo "  NOTE: $*"; problems=$((problems+1)); }
sum() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
same() { [ -f "$2" ] && [ "$(sum "$1")" = "$(sum "$2")" ]; }
has() { apk list -I 2>/dev/null | grep -q "^$1-$2 "; }
camera() { has libcamera "$CAMERA" && has libcamera-ipa "$CAMERA" && has libcamera-tools "$CAMERA"; }
packages() { has linux-postmarketos-qcom-msm8953 "$KERNEL" && camera; }
cameras() { [ "$(cam -l 2>/dev/null | grep -cE 'camera-sensor@(2d|36)')" = 2 ]; }

fetch() {
  mkdir -p "$C" && chmod 700 "$C" && [ -O "$C" ] && [ ! -L "$C" ] || die "cannot use $C"
  while read -r want name release; do
    [ "$(sum "$C/$name")" = "$want" ] && continue
    echo "  $name"
    wget -q -O "$C/$name" "$RELEASES/$release/$name" || die "could not download $name. Check the network and run this again"
    [ "$(sum "$C/$name")" = "$want" ] || die "$name is damaged or was changed. Run this again"
  done < "$D/packages.txt"
}

check() {
  bad=0
  line() { if [ "$2" = 0 ]; then echo "  ok       $1"; else echo "  MISSING  $1"; bad=1; fi; }
  has linux-postmarketos-qcom-msm8953 "$KERNEL"; line "kernel $KERNEL" $?
  [ "$(uname -r)" = "${KERNEL%-r*}-msm8953" ]; line "the phone is running it" $?
  camera; line "camera software $CAMERA" $?
  cameras; line "both cameras found" $?
  [ -s "$IPA/s5k3l8.yaml" ]; line "rear camera colours and autofocus" $?
  same "$D/files/ov5670.yaml" "$IPA/ov5670.yaml"; line "front camera colours" $?
  [ -e "/sys/class/leds/white:flash" ]; line "torch" $?
  same "$D/files/gps/gps-nmea" /usr/local/bin/gps-nmea && systemctl is-active -q gps-nmea.socket; line "GPS for the apps" $?
  grep -qs '^export GSK_RENDERER=gl' "$LOOK"; line "apps drawn by the graphics chip" $?
  [ $bad = 0 ] && echo "RESULT: OK, everything is there" || echo "RESULT: something is missing, see above"
  return $bad
}

case $MODE in
check) check; exit $?;;
download) fetch; echo "RESULT: OK, the packages in $C are complete"; exit 0;;
install) ;;
*) die "unknown option $MODE";;
esac

[ "$(id -u)" = 0 ] || die "run it with sudo"
tr '\0' '\n' < "$DT" | grep -qx xiaomi,markw || die "this is not a Redmi 4 Prime (markw)"
[ "$(uname -m)" = aarch64 ] || die "wrong processor type"
grep -qE '^VERSION_ID="?v?26\.12' /etc/os-release || die "this is for Nura 26.12, here is $(sed -n 's/^PRETTY_NAME=//p' /etc/os-release)"
[ "$H" ] && [ -d "$H" ] || die "no home folder for $U"
[ "$(df -Pk / | awk 'NR==2{print $4}')" -gt 1500000 ] || die "less than 1.5 GB free"
[ "$(df -Pk /boot | awk 'NR==2{print $4}')" -gt 80000 ] || die "less than 80 MB free in /boot"
B=$(cat /sys/class/power_supply/*/capacity 2>/dev/null | head -n 1)
[ "${B:-100}" -ge 30 ] || die "battery at $B%: charge it to 30% first"
P=$H/markw-private.tar.gz
W=$(mktemp -d) || exit 1; trap 'rm -rf "${W:?}"' EXIT
if [ -f "$P" ] && [ ! -L "$P" ]; then
  for f in s5k3l8.yaml world flatpaks settings authorized_keys; do
    tar xzOf "$P" "./$f" > "$W/$f" 2>/dev/null || : > "$W/$f"
  done
  [ -s "$W/s5k3l8.yaml" ] || die "$P is damaged. Copy it again. Nothing was changed"
elif [ ! -s "$IPA/s5k3l8.yaml" ]; then
  warn "there is no $P: the rear camera will have wrong colours and no autofocus. Copy it there and run this again whenever you like"
fi

echo "== 1/6 Downloading"
fetch
apk update >/dev/null || die "the package servers do not answer. Nothing was changed"

echo "== 2/6 Kernel and camera software"
if packages; then
  echo "  already installed"
else
  K=$H/kernel-before.tgz
  if [ ! -f "$K" ] && ! has linux-postmarketos-qcom-msm8953 "$KERNEL"; then
    tar czf "$K.part" -C / boot "usr/lib/modules/$(uname -r)" && mv "$K.part" "$K" || { rm -f "${K:?}.part"; die "could not save the old kernel. Nothing was changed"; }
    chown "$U" "$K"; echo "  the old kernel is saved in $K"
  fi
  set --
  while read -r _ name _; do set -- "$@" "$C/$name"; done < "$D/packages.txt"
  apk add --no-interactive --allow-untrusted "$@" ffmpeg python3 </dev/null || die "the packages were not installed. Do NOT restart, send Claude the text above"
  # Hold the camera packages by their high number, as Nura does, not by checksum
  apk add --no-interactive libcamera libcamera-ipa libcamera-tools </dev/null >/dev/null || warn "the camera packages stay pinned"
fi
packages || die "the packages are not the expected ones. Do NOT restart, tell Claude"
for f in boot/vmlinuz boot/initramfs boot/msm8953-xiaomi-markw.dtb boot/extlinux/extlinux.conf "usr/lib/modules/${KERNEL%-r*}-msm8953/modules.dep"; do
  [ -s "/$f" ] || die "/$f is missing. Do NOT restart, tell Claude"
done
grep -q 'atmel,maxtouch' /boot/msm8953-xiaomi-markw.dtb || die "/boot has another device tree. Do NOT restart, tell Claude"

echo "== 3/6 Camera colours"
mkdir -p "$IPA"
install -m 644 "$D/files/ov5670.yaml" "$IPA/ov5670.yaml" || warn "front camera colours not installed"
if [ -s "$W/s5k3l8.yaml" ]; then install -m 644 "$W/s5k3l8.yaml" "$IPA/s5k3l8.yaml" || warn "rear camera colours not installed"; fi

echo "== 4/6 GPS (up to 3 minutes)"
if same "$D/files/gps/gps-nmea" /usr/local/bin/gps-nmea && systemctl is-active -q gps-nmea.socket; then
  echo "  already installed"
elif sh "$D/files/gps/install.sh" > "$W/gps.log" 2>&1; then
  echo "  done"
else
  sed 's/^/  /' "$W/gps.log"; warn "the GPS part is not installed. Run this again after the restart"
fi

echo "== 5/6 Look and settings"
SUDO_USER=$U sh "$D/files/uifix.sh" square > "$W/ui.log" 2>&1 || warn "the look was not changed: $(tail -n 1 "$W/ui.log")"
as() { su "$U" -s /bin/sh -c "$1"; }
if [ -s "$W/authorized_keys" ]; then
  as "umask 077; F='$H/.ssh/authorized_keys'; mkdir -p '$H/.ssh' && touch \"\$F\" && while read -r l; do grep -qxF \"\$l\" \"\$F\" || echo \"\$l\" >> \"\$F\"; done" < "$W/authorized_keys" || warn "SSH keys not restored"
fi
BUS=/run/user/$(id -u "$U")/bus
if [ -s "$W/settings" ]; then
  if [ -S "$BUS" ]; then
    grep -E "^org\.gnome\.[a-z.]+ [a-z-]+ [a-z0-9.'-]+$" "$W/settings" > "$W/safe"
    as "export DBUS_SESSION_BUS_ADDRESS='unix:path=$BUS'; while read -r s k v; do gsettings set \"\$s\" \"\$k\" \"\$v\" </dev/null; done" < "$W/safe" || warn "some settings not restored"
  else warn "settings not restored: unlock the phone and run this again"; fi
fi

echo "== 6/6 Your apps"
if [ -s "$W/world" ]; then
  new=
  for p in $(sed 's/[<>=~@].*//' "$W/world" | grep -E '^[a-z0-9][a-zA-Z0-9._+-]*$'); do
    sed 's/[<>=~@].*//' /etc/apk/world | grep -qxF "$p" || new="$new $p"
  done
  for p in $new; do
    apk add --no-interactive "$p" </dev/null >"$W/apk.log" 2>&1 && echo "  $p" || warn "$p was not installed: $(tail -n 1 "$W/apk.log")"
  done
  [ "$new" ] || echo "  nothing to add"
fi
if [ -s "$W/flatpaks" ]; then
  for p in $(grep -E '^[A-Za-z0-9._-]+$' "$W/flatpaks"); do
    flatpak info "$p" >/dev/null 2>&1 </dev/null && continue
    echo "  $p (large, it can take several minutes)"
    flatpak install -y --noninteractive flathub "$p" </dev/null >"$W/apk.log" 2>&1 || warn "$p was not installed: $(tail -n 1 "$W/apk.log")"
  done
fi
sync
if [ $problems = 0 ]; then echo "RESULT: OK. Restart the phone, then run: sh install.sh check"
else echo "RESULT: installed, but read the $problems NOTE lines above. Restart the phone, then run: sh install.sh check"; fi
