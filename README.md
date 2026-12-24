# libcamera for the Xiaomi Redmi 4 Prime (markw)

Nura's libcamera package (`temp/libcamera` in pmaports, branch v26.12) plus one
patch, which tells libcamera about the phone's rear sensor, the Samsung S5K3L8:
black level, analogue gain, pixel size and test patterns. Without it libcamera
falls back to a cruder exposure control that is slow and overexposes.

This is not an official Nura or libcamera package; please don't report problems
with it to them. The patch was written with the help of an AI (Claude).

- `libcamera/`: the recipe. Only `0003-*.patch`, `pkgrel` and the checksum differ.
- `build.sh`, `test.sh`: build it, then install, update and undo it in a clean
  Alpine 3.25 container. GitHub runs both on every push to this branch.
- `keys/`: the public key of Nura's package repository, for the test.

Install, from the folder with the three files:

    sudo apk add --allow-untrusted ./libcamera-99990.8.0-r100.apk ./libcamera-ipa-99990.8.0-r100.apk ./libcamera-tools-99990.8.0-r100.apk && sudo apk add libcamera libcamera-ipa libcamera-tools

Go back to Nura's:

    sudo apk add libcamera=99990.8.0-r1 libcamera-ipa=99990.8.0-r1 libcamera-tools=99990.8.0-r1 && sudo apk add libcamera libcamera-ipa libcamera-tools
