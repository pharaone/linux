# Linux 7.4 for the Xiaomi Redmi 4 Prime (markw)

Linux 7.4 with the msm8953-mainline patches, rebased from
`barni2000/7.3/develop`. Unofficial and lightly tested.

## Status

Checked on one Redmi 4 Prime (Atmel touchscreen) running Nura:

- Reported working by the user: boot, Wi-Fi, battery indicator
- Detected by the kernel: touchscreen, haptics, sound card, headset jack,
  CPU frequency scaling (652 MHz to 2.0 GHz)
- Sleep: 11 of 11 s2idle cycles on one boot, with and without the charger,
  woken by the RTC and by the power key. Longer sleeps and repeated boots are
  still to be tested
- Not checked yet: speaker output, Bluetooth, modem, cameras

## Differences from the upstream fork

- `atmel,maxtouch` is enabled in the device tree and the FocalTech node is
  removed. Only use this on units with the Atmel controller (EBBG panel).
- `s5k2xx` and `sr556` are adapted to the 7.4 v4l2 pad operations.
- Sleep (s2idle) fixes from
  [omarchy-mobile-markw](https://github.com/Ganasa18/omarchy-mobile-markw):
  deferred USB role notifications and debounced role changes, I2C transfers
  refused while suspended, and two `pmi8994_fg` fixes. Without them a Redmi 4
  Prime froze on its first sleep.
- `packaging/markw` holds the config and the build script. The config comes
  from the Nura 7.1.3 package, updated to 7.4 and built with GCC, without BTF.

## Build

    packaging/markw/build.sh ../out-markw

## Install

    sudo apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-7.4.0-r1.apk

Back up `/boot` and `/usr/lib/modules` first.
