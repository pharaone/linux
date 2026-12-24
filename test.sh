#!/bin/sh
# Installs the built package over Nura's own, takes system updates, and goes
# back again. Runs as root in a fresh Alpine container, like the phone's system.
set -eu
V=99990.8.0
R=r103
P="libcamera libcamera-ipa libcamera-tools"
cp /src/keys/*.pub /etc/apk/keys/
sed -i '1i https://mirror.nura.eco/postmarketos/v26.12' /etc/apk/repositories
apk update -q
# all three packages are at this version
at() {
	apk list -I 2>/dev/null | grep '^libcamera' | sort | cut -d' ' -f1
	[ "$(apk list -I 2>/dev/null | grep -c "^libcamera.*-$1 ")" = 3 ]
}
files() { for p in $P; do apk info -qL $p; done | sort; }
# no package is held at one version
free() { grep '^libcamera' /etc/apk/world; ! grep -q '^libcamera.*[=<>~]' /etc/apk/world; }
fail() { echo "FAILED: $*"; exit 1; }
# the commands given in the README
install() {
	apk add --allow-untrusted ./libcamera-$V-$R.apk ./libcamera-ipa-$V-$R.apk ./libcamera-tools-$V-$R.apk &&
	apk add $P
}
undo() { apk add libcamera=$V-r1 libcamera-ipa=$V-r1 libcamera-tools=$V-r1 && apk add $P; }

echo "== Nura's own"
apk add -q libcamera libcamera-tools pipewire-spa-libcamera
at $V-r1 || fail "not Nura's version"
files > /tmp/files.nura

echo "== this one"
cd /src/out
sha256sum libcamera-$V-$R.apk libcamera-ipa-$V-$R.apk libcamera-tools-$V-$R.apk
install
at $V-$R || fail "not installed"
free || fail "held at one version"
files | diff /tmp/files.nura - || fail "other files than Nura's"
grep -q s5k3l8 /usr/lib/libcamera/ipa/ipa_softisp.so || fail "sensor missing from the ipa"
grep -q "one-shot AF" /usr/lib/libcamera/ipa/ipa_softisp.so || fail "autofocus missing from the ipa"
grep -q "when the scene changes" /usr/lib/libcamera/ipa/ipa_softisp.so || fail "refocus missing from the ipa"
if ldd /usr/bin/cam 2>&1 | grep -i "not found\|error"; then fail "missing libraries"; fi
cam -l

echo "== apk upgrade keeps it"
apk upgrade 2>&1 | tail -3
at $V-$R || fail "lost in an upgrade"

echo "== a newer version from Nura replaces it"
mkdir -p /tmp/new/aarch64; cd /tmp/new/aarch64
so=$(apk info -qP libcamera | sed -n 's/^\(so:[^=]*\)=.*/\1=9/p' | tr '\n' ' ')
apk mkpkg -q -I name:libcamera -I version:99990.8.1-r0 -I arch:aarch64 -I "provides:$so" -o libcamera-99990.8.1-r0.apk
for p in ipa tools; do
	apk mkpkg -q -I name:libcamera-$p -I version:99990.8.1-r0 -I arch:aarch64 -I "depends:libcamera=99990.8.1-r0" -o libcamera-$p-99990.8.1-r0.apk
done
apk mkndx -q --allow-untrusted -o APKINDEX.adb *.apk
apk upgrade --simulate --allow-untrusted -X /tmp/new/aarch64/APKINDEX.adb 2>&1 | tee /tmp/sim
[ "$(grep -c "Upgrading libcamera.*$R -> 99990.8.1-r0" /tmp/sim)" = 3 ] || fail "a newer version is not taken"

echo "== undo"
undo
at $V-r1 || fail "not back at Nura's version"
free || fail "held at one version"
files | diff /tmp/files.nura - || fail "files differ"
apk upgrade 2>&1 | tail -1
at $V-r1 || fail "undo did not last"

echo "== apk upgrade -a also goes back to Nura's"
cd /src/out; install >/dev/null; at $V-$R
apk upgrade -a 2>&1 | grep libcamera
echo "TEST OK"
