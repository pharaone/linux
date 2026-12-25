#!/bin/sh
# Pack the kernel that build.sh built as a Debian package for Mobian.
# Usage: packaging/markw/deb.sh <output directory of build.sh>
# Needs: dpkg-deb. PKGVER and PKGREL as in build.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
out=$(cd "$1" && pwd)
pkg="$out/pkg"
ver=${PKGVER:-7.4.0}
rel=${PKGREL:-$(sed -n 's/^rel=${PKGREL:-\([0-9]*\)}$/\1/p' "$here/build.sh")}
kver=$(cat "$pkg/usr/share/kernel/postmarketos-qcom-msm8953/kernel.release")
name=linux-image-$kver
deb="$out/deb"

rm -rf "${deb:?}"
mkdir -p "$deb/DEBIAN" "$deb/boot" "$deb/usr/lib/$name/qcom" "$deb/usr/lib/modules" \
	"$deb/usr/lib/udev/rules.d"
install -m644 "$pkg/boot/vmlinuz" "$deb/boot/vmlinuz-$kver"
install -m644 "$pkg/boot/config" "$deb/boot/config-$kver"
install -m644 "$pkg/boot/System.map" "$deb/boot/System.map-$kver"
install -m644 "$pkg/boot/dtbs/qcom/msm8953-xiaomi-markw.dtb" "$deb/usr/lib/$name/qcom/"
cp -a "$pkg/usr/lib/modules/$kver" "$deb/usr/lib/modules/"
install -m644 "$pkg"/usr/lib/udev/rules.d/7*-markw-*.rules "$deb/usr/lib/udev/rules.d/"

# markw-sensors had two of these modules and a rule, before the kernel was fixed
cat > "$deb/DEBIAN/control" <<EOF
Package: $name
Version: $ver+r$rel
Architecture: arm64
Maintainer: markw <markw@localhost>
Section: kernel
Priority: optional
Installed-Size: $(du -sk "$deb" | cut -f1)
Depends: kmod, linux-base
Conflicts: markw-sensors
Replaces: markw-sensors
Provides: wireguard-modules (= 1.0.0)
Homepage: https://github.com/pharaone/linux
Description: Linux for the Xiaomi Redmi 4 Prime (markw, Atmel touchscreen)
 The same kernel as the Nura package, for Mobian. Started by lk2nd without an
 initramfs.
EOF
for s in postinst postrm; do
	sed "s/@REL@/$kver/g" "$here/debian/$s" > "$deb/DEBIAN/$s"
	chmod 755 "$deb/DEBIAN/$s"
done
dpkg-deb -Zxz --root-owner-group -b "$deb" "$out/${name}_$ver+r${rel}_arm64.deb"
