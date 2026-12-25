#!/bin/bash
# Makes the microSD image from an installed system.
# Usage, as root: make-card.sh ROOT_FOLDER OUTPUT.img      Needs: fdisk e2fsprogs
set -euo pipefail
R=$(realpath "$1"); out=$2; SIZE_MB=${SIZE_MB:-7000}; BOOT_MB=${BOOT_MB:-256}
DISK_ID=$(sed -n 's/^PARTUUID=\([0-9a-f]\{8\}\)-02 .*/\1/p' "$R/etc/fstab"); [ -n "$DISK_ID" ]
if grep -q " $R/" /proc/mounts; then echo "STOP: $R is still in use"; exit 1; fi
# microSD layout: boot (ext2, the only kind lk2nd reads) and root (grows at the first start)
rm -f "$out"; truncate -s "${SIZE_MB}M" "$out"
s1=2048; n1=$((BOOT_MB*2048)); s2=$((s1+n1)); n2=$((SIZE_MB*2048-s2))
sfdisk -q "$out" <<T
label: dos
label-id: 0x$DISK_ID
start=$s1, size=$n1, type=83, bootable
start=$s2, size=$n2, type=83
T
mkfs.ext2 -q -F -L mobian_boot -O none,filetype,sparse_super,large_file -d "$R/boot" -E offset=$((s1*512)) "$out" ${BOOT_MB}M
# The root partition gets an empty /boot
E=$(mktemp -d); mount --bind "$E" "$R/boot"
mkfs.ext4 -q -F -L mobian_root -d "$R" -E offset=$((s2*512)) "$out" $((n2/2))k
umount "$R/boot"
sfdisk -V "$out"; sfdisk -l "$out"
echo "RESULT: $out"
