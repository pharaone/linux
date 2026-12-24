#!/bin/sh
# Installs the built package over Nura's own, takes a system update, and goes
# back again. Runs as root in a fresh Alpine container, like the phone's system.
set -eu
V=99990.8.0
cp /src/keys/*.pub /etc/apk/keys/
sed -i '1i https://mirror.nura.eco/postmarketos/v26.12' /etc/apk/repositories
apk update
ver() { apk list -I 2>/dev/null | grep camera | sort; }
use() { cam --version 2>&1 | head -2 || true; }

echo "== Nura's own"
apk add -q libcamera libcamera-tools pipewire-spa-libcamera
ver; cp /etc/apk/world /tmp/world.before
[ "$(apk list -I | grep -c "^libcamera.*-$V-r1 ")" = 3 ]
for p in libcamera libcamera-ipa libcamera-tools; do apk info -qL $p; done | sort > /tmp/files.nura

echo "== this one"
cd /src/out
apk add --allow-untrusted ./libcamera-$V-r100.apk ./libcamera-ipa-$V-r100.apk ./libcamera-tools-$V-r100.apk
ver; echo "world:"; cat /etc/apk/world
[ "$(apk list -I | grep -c "^libcamera.*-$V-r100 ")" = 3 ]
for p in libcamera libcamera-ipa libcamera-tools; do apk info -qL $p; done | sort > /tmp/files.new
diff /tmp/files.nura /tmp/files.new && echo "same files as Nura's"
grep -c s5k3l8 /usr/lib/libcamera/ipa/ipa_softisp.so
if ldd /usr/bin/cam 2>&1 | grep -i "not found\|error"; then exit 1; fi
cam -l

echo "== system update keeps it"
apk upgrade -a 2>&1 | tail -5; ver

echo "== back to Nura's"
apk add "libcamera=$V-r1" "libcamera-ipa=$V-r1" "libcamera-tools=$V-r1"
ver
[ "$(apk list -I | grep -c "^libcamera.*-$V-r1 ")" = 3 ]
echo "world:"; cat /etc/apk/world
for p in libcamera libcamera-ipa libcamera-tools; do apk info -qL $p; done | sort | diff /tmp/files.nura - && echo "files are back"
apk audit --system 2>/dev/null | grep -i camera && exit 1
echo "TEST OK"
