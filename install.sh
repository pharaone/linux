#!/bin/sh
# Run on the phone, from this folder: sudo sh install.sh, or sudo sh install.sh undo.
# Lets Maps and the other apps use the GPS of the modem.
B=/usr/local/bin/gps-nmea; G=/usr/local/bin/gps-satellites; U=/etc/systemd/system; C=/etc/geoclue/conf.d/90-gps-nmea.conf
D=$(cd "$(dirname "$0")" && pwd); cd "$D" || exit 1
[ "$(id -u)" = 0 ] || { echo "STOP: run it with sudo"; exit 1; }
remove() {
  systemctl disable --now gps-nmea.socket >/dev/null 2>&1
  systemctl stop 'gps-nmea@*.service' >/dev/null 2>&1
  rm -f "$B" "$G" "$U/gps-nmea.socket" "$U/gps-nmea@.service" "$C"
  rm -f /var/lib/gps-nmea/new /var/lib/gps-nmea/done /var/lib/gps-nmea/source; rmdir /var/lib/gps-nmea 2>/dev/null
  systemctl daemon-reload; systemctl try-restart geoclue
}
valid() { qmicli -d qrtr://0 --loc-get-predicted-orbits-data-validity 2>&1 | tail -n 1; }
if [ "$1" = undo ]; then remove; echo "RESULT: OK, everything is as before."; exit 0; fi
for t in systemctl mmcli awk grep wget python3; do command -v $t >/dev/null || { echo "STOP: $t is missing. Nothing was changed"; exit 1; }; done
grep -q '^geoclue:' /etc/group || { echo "STOP: no geoclue group. Nothing was changed"; exit 1; }
grep -qs '^[[:space:]]*nmea-socket' /etc/geoclue/geoclue.conf && { echo "STOP: another GPS source is already set. Nothing was changed"; exit 1; }
python3 -c 'import socket; socket.AF_QIPCRTR' 2>/dev/null || { echo "STOP: python cannot talk to the modem. Nothing was changed"; exit 1; }
mkdir -p /usr/local/bin /etc/geoclue/conf.d
systemctl stop 'gps-nmea@*.service' >/dev/null 2>&1
install -m 755 gps-nmea "$B" && install -m 755 gps-satellites "$G" && install -m 644 gps-nmea.socket 'gps-nmea@.service' "$U/" && install -m 644 90-gps-nmea.conf "$C" &&
systemctl daemon-reload && systemctl enable --now gps-nmea.socket || { remove; echo "STOP: it did not work, everything is as before"; exit 1; }
systemctl try-restart geoclue
systemctl is-active -q gps-nmea.socket && [ -S /run/gps-nmea.sock ] || { remove; echo "STOP: the GPS line did not start, everything is as before"; exit 1; }
echo "Looking for the satellite data that this modem accepts, up to 2 minutes:"
"$B" find || echo "None is accepted: the GPS works without it, the first position just takes longer"
echo "Satellite data now: $(valid)"
echo "RESULT: OK. The GPS turns on by itself when an app asks for the position."
