# Linux 7.4 for Qualcomm MSM8953 devices

Linux 7.4 with the msm8953-mainline patches, rebased from
`barni2000/7.3/develop`. It covers the MSM8953, APQ8053, SDM450 and SDM632
devices supported there and has no device-specific changes on top.
Unofficial.

## Differences from the upstream fork

- `s5k2xx` and `sr556` are adapted to the 7.4 v4l2 pad operations.
- Sleep (s2idle) fixes from
  [omarchy-mobile-markw](https://github.com/Ganasa18/omarchy-mobile-markw):
  deferred USB role notifications and debounced role changes, I2C transfers
  refused while suspended, and two `pmi8994_fg` fixes. Without them a Redmi 4
  Prime froze on its first sleep.
- `packaging/msm8953` holds the config and the build script. The config comes
  from the Nura 7.1.3 package, updated to 7.4 and built with GCC, without BTF.
  Drivers used by other MSM8953 devices are enabled on top, such as the PMI632
  LCDB regulator (Fairphone 3, Redmi 7).

## Status

This branch is build-tested only. The `7.4.0/markw` branch, which shares the
same patches, boots and sleeps on a Redmi 4 Prime with an Atmel touchscreen.

The touchscreen is left to lk2nd, as in the upstream fork. Redmi 4 Prime units
with the Atmel controller need `7.4.0/markw` for touch to work.

## Build

    packaging/msm8953/build.sh ../out-msm8953

## Install

    sudo apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-7.4.0-r1.apk

Back up `/boot` and `/usr/lib/modules` first.
