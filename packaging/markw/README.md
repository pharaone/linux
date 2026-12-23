# Linux 7.4 for the Xiaomi Redmi 4 Prime (markw)

Linux 7.4 with the msm8953-mainline patches, rebased from
`barni2000/7.3/develop`. Unofficial and lightly tested.

## Status

Checked on one Redmi 4 Prime (Atmel touchscreen) running Nura:

- Reported working by the user: boot, Wi-Fi, battery indicator
- Detected by the kernel: touchscreen, haptics, sound card, headset jack,
  CPU frequency scaling (652 MHz to 2.0 GHz)
- Not checked yet: speaker output, Bluetooth, modem, cameras, suspend/resume

## Differences from the upstream fork

- `atmel,maxtouch` is enabled in the device tree and the FocalTech node is
  removed. Only use this on units with the Atmel controller (EBBG panel).
- `s5k2xx` and `sr556` are adapted to the 7.4 v4l2 pad operations.
- `packaging/markw` holds the config and the build script. The config comes
  from the Nura 7.1.3 package, updated to 7.4 and built with GCC, without BTF.

## Build

    packaging/markw/build.sh ../out-markw

## Install

    sudo apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-7.4.0-r0.apk

Back up `/boot` and `/usr/lib/modules` first.
