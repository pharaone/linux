#!/bin/sh
# Builds the package. Runs as root in a throwaway Alpine container, with this
# directory at /src and the result going to /src/out.
set -eu
apk add -q alpine-sdk
abuild-keygen -a -n
cp ~/.config/abuild/*.rsa.pub /etc/apk/keys/
export DISTFILES_MIRROR=https://distfiles.alpinelinux.org/distfiles/v3.25
export REPODEST=/tmp/repo
cp -r /src/libcamera /tmp/libcamera
cd /tmp/libcamera
abuild -F verify || { abuild -F fetch; abuild -F verify; }
abuild -F -r
mkdir -p /src/out
find /tmp/repo -name '*.apk' -exec cp {} /src/out/ \;
ls -l /src/out
