#!/bin/bash
# Checks an image made by build-image.sh before it is published. Usage, as root: test-image.sh IMAGE
set -u
img=$1; m=$(mktemp -d); b=$(mktemp -d); bad=0
check() { t=$1; shift; if "$@" >/dev/null 2>&1; then echo "ok    $t"; else echo "FAIL  $t"; bad=1; fi; }
none() { [ -z "$(find "$@" 2>/dev/null | head -n 5 | tee /dev/stderr)" ]; }
pkg() { dpkg-query --admindir="$m/var/lib/dpkg" -W -f='${db:Status-Abbrev} ${Package} ${Version}\n' "$1" 2>/dev/null | grep '^ii'; }
read -r s1 s2 < <(sfdisk -J "$img" | python3 -c 'import json,sys; print(*[p["start"] for p in json.load(sys.stdin)["partitiontable"]["partitions"]])')
id=$(sfdisk --disk-id "$img"); id=${id#0x}
trap 'umount "$m/boot" "$m" "$b"; rmdir "$m" "$b"' EXIT
mount -o loop,ro,offset=$((s1*512)),sizelimit=$(((s2-s1)*512)) "$img" "$b" || exit 1
mount -o loop,ro,noload,offset=$((s2*512)),sizelimit=$(($(stat -c %s "$img")-s2*512)) "$img" "$m" || exit 1
mount --bind "$b" "$m/boot" || exit 1
K=$(cd "$m/boot" && ls vmlinuz-* | sed 's/vmlinuz-//'); X=$m/boot/extlinux/extlinux.conf; U=$m/etc/systemd/system

echo "== Starts"
check "MBR partition table, as lk2nd wants" sh -c "sfdisk -J '$img' | grep -q '\"label\": *\"dos\"'"
check "one kernel ($K)" test "$(wc -w <<<"$K")" = 1
check "boot entry: kernel and device tree are there" sh -c "grep -q '/vmlinuz-$K\$' '$X' && test -s '$m/boot/msm8953-xiaomi-markw.dtb-$K'"
check "boot entry: root is this image's second partition" grep -q "root=PARTUUID=$id-02 " "$X"
check "kernel, device tree and entry fit lk2nd (50 MB)" test "$(du -cb "$m/boot/vmlinuz-$K" "$m/boot/msm8953-xiaomi-markw.dtb-$K" | tail -n1 | cut -f1)" -lt 50000000
check "modules of that kernel" test -s "$m/usr/lib/modules/$K/modules.dep"
for s in msm-firmware-loader.service markw-grow.service markw-sim.service gps-nmea.socket; do
  check "$s starts by itself" sh -c "ls '$U'/*.wants/$s"
done
for p in "linux-image-$K" markw-support libcamera-ipa phosh phrog modemmanager; do check "package: $(pkg "$p")" pkg "$p"; done
check "our camera library" sh -c "dpkg-query --admindir='$m/var/lib/dpkg' -W libcamera0.8 | grep -q +markw"
check "no half installed package" test -z "$(dpkg-query --admindir="$m/var/lib/dpkg" -W -f='${db:Status-Abbrev} ${Package}\n' | grep -vE '^(ii|rc) ')"

echo "== Never writes to the phone"
for p in qcom-support-common qcom-phone-utils droid-juicer; do check "without $p" test -z "$(pkg $p)"; done
check "modem storage is read only" grep -q '^ExecStart=/usr/bin/rmtfs .*-r' "$m/usr/lib/systemd/system/rmtfs.service"

echo "== Nothing private"
check "no camera data of a single phone" none "$m" -xdev -name '*s5k3l8*.yaml'
check "no graphics firmware from Xiaomi" none "$m/usr/lib/firmware" -name 'a506_zap*'
check "no SSH keys, no SSH identity" none "$m/etc/ssh" "$m/home" "$m/root" -name 'ssh_host_*' -o -name authorized_keys -o -name 'id_*' -o -name known_hosts
check "no machine identity" test ! -s "$m/etc/machine-id"
check "no Wi-Fi networks" none "$m/etc/NetworkManager/system-connections" -type f
check "no shell history" none "$m/root" "$m/home" -name '.*history'
check "no proxy of the build machine" none "$m/etc/apt/apt.conf.d" -name '*proxy*'
check "password only on the screen, not over SSH" grep -rqx 'PasswordAuthentication no' "$m/etc/ssh/sshd_config.d"
echo; [ $bad = 0 ] && echo "RESULT: passed" || echo "RESULT: FAILED"; exit $bad
