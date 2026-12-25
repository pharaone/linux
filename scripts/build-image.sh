#!/bin/bash
# Builds Mobian (Debian testing + Phosh) for a microSD card of the Redmi 4 Prime.
# Usage, as root: build-image.sh OUTPUT.img [authorized_keys]
# Needs: mmdebstrap fdisk e2fsprogs, and qemu-user-static when not on arm64.
# The folder debs/ next to scripts/ holds the packages that Debian does not have: the kernel
# (linux-image-*, from the releases) and the camera library (from libcamera/build.sh).
set -euo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive
out=$(realpath -m "$1"); keys=${2:-}
here=$(cd "$(dirname "$0")/.." && pwd)
W=${WORK:-$(dirname "$out")/markw-work}; R=${W:?}/root
SUITE=${SUITE:-forky}; SIZE_MB=${SIZE_MB:-7000}; BOOT_MB=256
DEB=${DEB:-https://deb.debian.org/debian}; MOB=${MOB:-https://repo.mobian.org}
USERNAME=mobian; PASSWORD=${PASSWORD:-1234}
HOSTFILES=${HOSTFILES:-}      # proxy settings of the build machine, not kept in the image
mkdir -p "$W"
. "$here/scripts/packages.sh"
debs=$here/debs
set -- "$debs"/linux-image-*_arm64.deb
[ $# = 1 ] && [ -f "$1" ] || { echo "STOP: one kernel package is needed in $debs"; exit 1; }
ls "$debs"/libcamera-ipa_*+markw*_arm64.deb >/dev/null || { echo "STOP: the camera library is missing in $debs"; exit 1; }

if [ ! -e "$W/rootfs.done" ]; then
  [ ! -e "$R" ] || { echo "STOP: an unfinished system is in $R, use another WORK folder"; exit 1; }
  mmdebstrap ${DEBIAN_KEYRING:+--keyring="$DEBIAN_KEYRING"} --arch=arm64 --variant=minbase --include="ca-certificates,mobian-archive-keyring,$BASE" \
    "$SUITE" "$R" "deb [signed-by=${DEBIAN_KEYRING:-/usr/share/keyrings/debian-archive-keyring.gpg}] $DEB $SUITE main non-free-firmware"
  touch "$W/rootfs.done"
fi
in_root() { chroot "$R" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"; }
mounts() {
  mount -t proc proc "$R/proc"; mount -t sysfs -o ro sysfs "$R/sys"
  mount -t tmpfs -o mode=755 dev "$R/dev"; mkdir "$R/dev/pts"
  for n in null zero full random urandom tty; do : > "$R/dev/$n"; mount --bind "/dev/$n" "$R/dev/$n"; done
  mount -t devpts -o newinstance,ptmxmode=0666 devpts "$R/dev/pts"; ln -s pts/ptmx "$R/dev/ptmx"
  ln -s /proc/self/fd "$R/dev/fd"
}
umounts() { for m in dev sys proc; do ! mountpoint -q "$R/$m" || umount -R "$R/$m"; done; }
trap umounts EXIT; umounts; mounts
printf '#!/bin/sh\nexit 101\n' > "$R/usr/sbin/policy-rc.d"; chmod 755 "$R/usr/sbin/policy-rc.d"
[ -z "$HOSTFILES" ] || cp -a "$HOSTFILES"/. "$R/"
DK=$(cd "$R" && ls usr/share/keyrings/debian-archive-keyring.* | head -n 1)
echo "deb [signed-by=/$DK] $DEB $SUITE main non-free-firmware" > "$R/etc/apt/sources.list"
sed -i -e "s#^URIs:.*#URIs: $MOB/#" -e "s/^Suites:.*/Suites: $SUITE/" -e "s/^Components:.*/Components: main non-free-firmware/" "$R/etc/apt/sources.list.d/mobian.sources"
printf 'Package: *\nPin: release o=Mobian\nPin-Priority: 700\n' > "$R/etc/apt/preferences.d/00-mobian-priority"
in_root apt-get update
in_root apt-get install -y --no-install-recommends $MOBIAN
in_root apt-get install -y --no-install-recommends $PHONE

# The phone's own parts
S=$(mktemp -d "$W/support.XXXX"); cp -r "$here/device/." "$S/"; mkdir -p "$S/usr/lib/firmware/msm-firmware-loader"
find "$S" -type d -exec chmod 755 {} +; find "$S" -type f -exec chmod 644 {} +
chmod 755 "$S"/DEBIAN/p* "$S"/usr/sbin/* "$S"/usr/libexec/* "$S"/etc/kernel/*/zz-lk2nd
dpkg-deb --root-owner-group -b "$S" "$W/markw-support.deb"
cp "$W/markw-support.deb" "$debs"/linux-image-*_arm64.deb "$R/var/cache/apt/archives/"

# lk2nd reads only the old MBR partition table on a microSD, not GPT
DISK_ID=$(od -An -N4 -tx4 /dev/urandom | tr -d ' '); BOOT_ID=$DISK_ID-01; ROOT_ID=$DISK_ID-02
echo "CMDLINE=\"root=PARTUUID=$ROOT_ID rootwait ro console=tty0 loglevel=4 ${CMDLINE_EXTRA:-}\"" > "$R/etc/default/lk2nd"
cat > "$R/etc/fstab" <<F
PARTUUID=$ROOT_ID / ext4 defaults,noatime,x-systemd.growfs 0 1
PARTUUID=$BOOT_ID /boot ext2 defaults,noatime 0 2
F
sed -i 's/^update_initramfs=.*/update_initramfs=no/' "$R/etc/initramfs-tools/update-initramfs.conf"
find "${R:?}/boot" -name 'initrd*' -delete
in_root sh -c 'apt-get install -y --no-install-recommends --reinstall --allow-downgrades /var/cache/apt/archives/markw-support.deb /var/cache/apt/archives/linux-image-*_arm64.deb'
# Our camera library: autofocus, and the colours of the front camera
install -m644 "$debs"/*+markw*_arm64.deb "$R/var/cache/apt/archives/"
in_root sh -c 'cd /var/cache/apt/archives && apt-get install -y --no-install-recommends ./*+markw*_arm64.deb'
in_root sh -c "id $USERNAME >/dev/null 2>&1 || adduser --gecos Mobian --disabled-password --shell /bin/bash $USERNAME
for g in sudo bluetooth plugdev feedbackd video render audio input netdev dialout; do getent group \$g >/dev/null && adduser $USERNAME \$g >/dev/null || true; done
echo '$USERNAME:$PASSWORD' | chpasswd"
echo LANG=${LANG_PHONE:-it_IT.UTF-8} > "$R/etc/locale.conf"; ln -sfn "/usr/share/zoneinfo/${TZ_PHONE:-Europe/Rome}" "$R/etc/localtime"
echo markw > "$R/etc/hostname"; printf '127.0.0.1 localhost\n127.0.1.1 markw\n::1 localhost\n' > "$R/etc/hosts"
in_root systemctl mask systemd-firstboot.service
in_root systemctl set-default graphical.target
in_root systemctl disable getty@tty1.service NetworkManager-wait-online.service
mkdir -p "$R/etc/ssh/sshd_config.d"
echo 'PasswordAuthentication no' > "$R/etc/ssh/sshd_config.d/10-keys-only.conf"   # the first password is public
rm -f "${R:?}"/etc/ssh/ssh_host_*
if [ -n "$keys" ]; then
  install -d -m700 "$R/home/$USERNAME/.ssh"; install -m600 "$keys" "$R/home/$USERNAME/.ssh/authorized_keys"
  in_root chown -R "$USERNAME:$USERNAME" "/home/$USERNAME/.ssh"
fi

# Nothing in here may write to the phone: not its bootloader, not the modem storage
grep -q '^ExecStart=/usr/bin/rmtfs .*-r' "$R/usr/lib/systemd/system/rmtfs.service" || { echo "STOP: rmtfs would write the modem storage"; exit 1; }
if in_root dpkg -s qcom-support-common qcom-phone-utils droid-juicer 2>/dev/null | grep '^Status: install ok'; then echo "STOP: a package that writes to the phone is installed"; exit 1; fi
if find "$R/etc/kernel" "$R/usr/share/kernel" -name '*bootimg*' 2>/dev/null | grep .; then echo "STOP: something writes boot images"; exit 1; fi

in_root apt-get clean
[ -z "$HOSTFILES" ] || (cd "$HOSTFILES" && find . -type f) | while read -r f; do rm -f "${R:?}/$f"; done
rm -f "${R:?}/usr/sbin/policy-rc.d" "${R:?}/var/lib/dbus/machine-id"
find "${R:?}/var/lib/apt/lists" -type f -delete
: > "$R/etc/machine-id"   # empty: made at the first start, without resetting the enabled services
rm -f "${R:?}/etc/resolv.conf"; ln -s ../run/NetworkManager/resolv.conf "$R/etc/resolv.conf"
umounts

SIZE_MB=$SIZE_MB BOOT_MB=$BOOT_MB bash "$here/scripts/make-card.sh" "$R" "$out"
