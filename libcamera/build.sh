#!/bin/sh
# Builds Debian's libcamera with our patches: autofocus, the rear camera's sensor, fixes.
# Usage, as root in Debian forky on arm64: build.sh PATCHES_FOLDER OUTPUT_FOLDER
# The patches are in the branch libcamera-markw, folder libcamera.
set -eu
patches=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2"); here=$(cd "$(dirname "$0")" && pwd)
export DEBIAN_FRONTEND=noninteractive DEBEMAIL=markw@localhost DEBFULLNAME=markw
echo 'deb-src https://deb.debian.org/debian forky main' > /etc/apt/sources.list.d/src.list
apt-get update -q
apt-get install -qy --no-install-recommends build-essential devscripts dpkg-dev
W=$(mktemp -d); cd "$W"
apt-get source -q --download-only libcamera
dpkg-source --skip-patches -x libcamera_*.dsc src
cd src
# This one only turns off tests, and ours does not fit after it. dpkg-buildpackage applies the others
sed -i '/^skip_failing_tests.patch$/d' debian/patches/series
V=$(dpkg-parsechangelog -S Version)
case $V in 0.8.0-*) ;; *) echo "STOP: Debian has libcamera $V now. Check libcamera/control, rules and the patches"; exit 1;; esac
n=0
for p in "$patches"/0*.patch; do patch -p1 -N --no-backup-if-mismatch < "$p"; n=$((n+1)); done
[ $n -gt 0 ] || { echo "STOP: no patches in $patches"; exit 1; }
# Fewer packages than Debian: no Python, no qcam, no manual
install -m644 "$here/control" debian/control; install -m755 "$here/rules" debian/rules
[ ! -e src/ipa/softisp/data/ov5670.yaml ] || { echo "STOP: libcamera has its own ov5670.yaml now"; exit 1; }
cp "$here/ov5670.yaml" debian/; echo "debian/ov5670.yaml usr/share/libcamera/ipa/softisp" >> debian/libcamera-ipa.install
dch --force-distribution -D forky -v "$V+markw2" "Xiaomi Redmi 4 Prime (markw): $n patches and the front camera's colours, github.com/pharaone/linux."
apt-get build-dep -qy --no-install-recommends ./
DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -Pnocheck -B -uc -us
# Debian's whole test suite needs cameras; these three cover what the patches add
for t in simple-ipa-af swstats-cpu-focus simple-pipeline-lens; do meson test -C obj-* --no-rebuild --print-errorlogs "$t"; done
cp ../*+markw2_arm64.deb "$out/"; rm -f "$out"/*-dbgsym_*
ls -l "$out"
