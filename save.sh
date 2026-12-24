#!/bin/sh
# Run on the phone, without sudo. Collects in one file what is not on GitHub:
# the colours of the rear camera (they hold data of this one phone), the list
# of the apps, a few settings and the public SSH keys. Keep the file private.
set -u
OUT=$HOME/markw-private.tar.gz
W=$(mktemp -d) || exit 1
trap 'rm -rf "${W:?}"' EXIT
umask 077
S=/etc/libcamera/ipa/softisp/s5k3l8.yaml
[ -s "$S" ] || { echo "STOP: $S is missing, the rear camera has no colours to save"; exit 1; }
cp "$S" "$W/s5k3l8.yaml" && cp "/etc/apk/world" "$W/world" || exit 1
[ ! -s "$HOME/.ssh/authorized_keys" ] || cp "$HOME/.ssh/authorized_keys" "$W/authorized_keys"
flatpak list --app --columns=application 2>/dev/null | grep -E '^[A-Za-z0-9._-]+$' > "$W/flatpaks"
# Only these settings: a full copy would hold the history and the accounts
while read -r schema key; do
  v=$(gsettings get "$schema" "$key" 2>/dev/null) && echo "$schema $key $v"
done > "$W/settings" <<'K'
org.gnome.desktop.interface enable-animations
org.gnome.desktop.interface show-battery-percentage
org.gnome.desktop.interface color-scheme
org.gnome.desktop.interface text-scaling-factor
org.gnome.system.location enabled
K
tar czf "$OUT.new" -C "$W" . && tar tzf "$OUT.new" >/dev/null && mv "$OUT.new" "$OUT" || { echo "STOP: could not write $OUT"; exit 1; }
echo "RESULT: OK, saved in $OUT"
echo "Copy it to the Mac. Photos, documents and accounts are NOT in it."
