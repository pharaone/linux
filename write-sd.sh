#!/bin/sh
# Writes Mobian on the microSD card that is in the phone. Run it on the phone, in Nura:
#   sudo sh write-sd.sh mobian-markw.img.xz
# ERASES THE WHOLE microSD CARD. It never writes to the phone's internal memory.
set -u
SYS=${SYS:-/sys}; DEV=${DEV:-/dev}; FW=${FW:-/usr/lib/firmware}
die() { echo "STOP: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "run it with sudo"
img=${1:-}; [ -s "$img.sha256" ] || die "give the name of the .img.xz file, with its .sha256 file next to it"
# The image is one file, or parts named .img.xz.1, .2, .3
if [ -s "$img" ]; then set -- "$img"; else set -- "$img".[0-9]; fi
[ -s "$1" ] || die "$img is not here, and neither are its parts"
command -v xz >/dev/null || die "xz is missing: sudo apk add xz"

# The card: a disk that the kernel says is SD (the internal memory says MMC)
card=
for d in "$SYS"/block/mmcblk*; do
  [ "$(cat "$d/device/type" 2>/dev/null)" = SD ] || continue
  [ -z "$card" ] || die "more than one card found"
  card=${d##*/}
done
[ -n "$card" ] || die "no microSD card found. Turn the phone off, insert it, and try again"
sectors=$(cat "$SYS/block/$card/size")
need=$(sed -n 's/^bytes //p' "$img.sha256"); want=$(sed -n 's/^image //p' "$img.sha256"); file=$(sed -n 's/^file //p' "$img.sha256")
[ -n "$need" ] && [ -n "$want" ] && [ -n "$file" ] || die "the .sha256 file is not complete"
[ $((sectors * 512)) -ge "$need" ] || die "the card is too small: it needs at least $((need / 1000000000 + 1)) GB"
if grep -q "^/dev/$card" /proc/mounts /proc/swaps; then
  echo "The card is in use:"; grep -h "^/dev/$card" /proc/mounts /proc/swaps | cut -d' ' -f1,2
  die "eject it in the Files app, without taking it out, and try again"
fi
# While this lock is held, the system does not open or mount the new card, which would spoil the check
exec 9<"$DEV/$card"
if command -v flock >/dev/null; then flock -n 9 || die "another program is using the card"; fi
echo "Checking the file..."
[ "$(cat "$@" | sha256sum | cut -d' ' -f1)" = "$file" ] || die "a file is damaged or missing, copy them again"

echo "microSD: $card, $((sectors / 2000000)) GB, $(cat "$SYS/block/$card/device/name" 2>/dev/null)"
echo "EVERYTHING on this card will be erased. The phone's own memory is not touched."
printf 'Type YES to go on: '; read -r a; [ "$a" = YES ] || die "nothing was changed"

echo "Writing, 5 to 20 minutes. Keep the phone on..."
cat "$@" | xz -dc | dd of="$DEV/$card" bs=4M conv=fsync 2>/dev/null || die "writing failed, the card may be bad"
sync
echo "Reading it back..."
echo 3 > /proc/sys/vm/drop_caches 2>/dev/null
[ "$(head -c "$need" "$DEV/$card" | sha256sum | cut -d' ' -f1)" = "$want" ] || die "the card does not hold what was written: use another card"

# Three things come from Nura: the graphics chip's firmware (without it the screen stays black),
# the SSH keys, because Mobian accepts keys only, not the password, and the colours of the rear
# camera, which hold data of this one phone and are not in the image
zap=qcom/msm8953/xiaomi/markw; keys=/home/${SUDO_USER:-user}/.ssh/authorized_keys; m=$(mktemp -d); gpu=; ok=; cam=
rear=${REAR:-/etc/libcamera/ipa/softisp/s5k3l8.yaml}
blockdev --rereadpt "$DEV/$card" 2>/dev/null; sleep 2
if mount -t ext4 "$DEV/${card}p2" "$m"; then
  to=$m/usr/lib/firmware/$zap
  if [ -s "$FW/$zap/a506_zap.mdt" ] && mkdir -p "$to" && cp "$FW/$zap"/a506_zap.* "$to/"; then
    chown -R 0:0 "$m/usr/lib/firmware/qcom/msm8953"; chmod 644 "$to"/a506_zap.*; gpu=1
  fi
  to=$m/usr/share/libcamera/ipa/softisp
  if [ -s "$rear" ] && [ -d "$to" ] && cp "$rear" "$to/s5k3l8.yaml"; then
    chown 0:0 "$to/s5k3l8.yaml"; chmod 644 "$to/s5k3l8.yaml"; cam=1
  fi
  h=$m/home/mobian
  if [ -s "$keys" ] && [ -d "$h" ] && mkdir -p "$h/.ssh" && cp "$keys" "$h/.ssh/authorized_keys"; then
    own=$(stat -c %u:%g "$h"); chown -R "$own" "$h/.ssh"; chmod 700 "$h/.ssh"; chmod 600 "$h/.ssh/authorized_keys"; ok=1
  fi
  sync; umount "$m" || gpu=
fi
rmdir "$m" 2>/dev/null
[ "$ok" ] && echo "SSH keys copied" || echo "NOTE: SSH keys not copied. Mobian starts all the same, only access from the Mac is missing"
[ "$cam" ] && echo "Rear camera colours copied" || echo "NOTE: no rear camera colours in Nura: that camera works, without autofocus and with plain colours"
[ "$gpu" ] || die "the card is written, but the graphics firmware (a506_zap) was not copied: Mobian would stay on a black screen"
echo "Graphics firmware copied"
echo "RESULT: OK. Restart the phone to start Mobian. Without the card, Nura starts."
