# GPS without a SIM on the Xiaomi Redmi 4 Prime (markw)

Without a SIM, Maps on Nura (formerly postmarketOS) shows the city of the internet
provider: GeoClue uses the GPS of a modem only when ModemManager has enabled that modem,
and it never does without a SIM. The GPS itself works without one.

This small service connects the two. GeoClue can read positions from a socket
(`nmea-socket`): when an app asks for the position, systemd starts `gps-nmea`, which turns
the GPS on through ModemManager and passes the positions on. When the app is done, the GPS
goes off again.

Tested on one phone, with systemd, GeoClue 2.8.2, ModemManager 1.25.95 and no SIM. With a
SIM it is untested. Made with the help of an AI (Claude). Not an official Nura package:
please don't report problems with it to them.

## Install and undo

On the phone, from this folder:

    sudo sh install.sh

To remove it:

    sudo sh install.sh undo

## What to expect

- Near a window the first position took about 5 minutes after a restart, and 8 seconds when
  the GPS had been used shortly before. Until then apps get the position from Wi-Fi or
  the internet address.
- Indoors, away from windows, there may be no GPS position at all.
- At each start the GPS is given the time of the phone.
- The installer also tries four files with satellite data from Qualcomm's servers
  (`xtrapath1.izatcloud.net` and 2, 3), which can shorten the first wait, and keeps using
  the one that the modem accepts, downloading it at most every 3 days. The modem of the
  phone tested here accepts none of them, and then nothing more is downloaded.

## Files

- `gps-nmea`: turns the GPS on and off and passes the positions on
- `gps-satellites`: gives the modem the time and the satellite data. ModemManager can load
  that data too, but here it stopped halfway and confused the modem until the next restart
- `gps-nmea.socket`, `gps-nmea@.service`: the systemd side; only GeoClue can connect
- `90-gps-nmea.conf`: tells GeoClue about the socket
