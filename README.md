# libcamera for the Xiaomi Redmi 4 Prime (markw)

Nura's libcamera package (`temp/libcamera` in pmaports, branch v26.12) plus:

- one patch that tells libcamera about the phone's rear sensor, the Samsung S5K3L8:
  black level, analogue gain, pixel size and test patterns. Without it libcamera
  falls back to a cruder exposure control that is slow and overexposes;
- autofocus for the rear camera, see below.

This is not an official Nura or libcamera package; please don't report problems
with it to them. The sensor patch and the move of the
autofocus to 0.8.0 were made with the help of an AI (Claude).

- `libcamera/`: the recipe. Only `0003-*.patch` to `0016-*.patch`, `pkgrel` and the
  checksums differ.
- `tuning/`: the colours of the front camera, see below.
- `build.sh`, `test.sh`: build it, then install, update and undo it in a clean
  Alpine 3.25 container. GitHub runs both on every push to this branch.
- `keys/`: the public key of Nura's package repository, for the test.

## Autofocus

`0004` to `0009` are by Kostiantyn Andriiuk (github.com/kotXio/postmarketos-xiaomi-vince),
`0010` and `0011` by Dimitris Vagiakakos (github.com/sv1sjp/mi-max2-oxygen-msm8953-nura-drivers),
written for libcamera 0.7.1 and moved to 0.8.0 here. New here:

- `0012` releases the lens motor when the camera stops, so that it doesn't draw
  current in the background;
- `0013` focuses again when the scene changes (`refocus`);
- `0014` and `0015`: with the GPU debayer, exposure, white balance and focus were
  measured in the top left corner of the frame when the picture is smaller than it.
  Now they are measured on the picture;
- `0016` keeps the exposure still while lens positions are compared: moving the lens
  changes the brightness, and the scan could fail with `exposure-unstable`.

It focuses when the camera starts, and only if the sensor's tuning file has an `Af`
block. For this phone, in `/etc/libcamera/ipa/softisp/s5k3l8.yaml`:

      - Af:
          autoTrigger: true
          refocus: true
          infinity: 160
          macro: 640
          coarseStep: 48
          fineStep: 16
          settleFrames: 2
          metricFrames: 1
          aeMinimumFrames: 12
          aeWindowFrames: 12
          aeMaximumFrames: 180
          maximumMetricFrames: 60
          aeMaximumRatio: 1.05
          maximumExposureRatio: 1.25
          minimumFocusSpread: 0.05
          minimumMean: 8.0
          maximumMean: 247.0
          maximumClippedFraction: 0.30
          minimumScore: 0.0
          confirmationMinimumRatio: 0.80
          confirmationMaximumRatio: 1.25

Remove that block before going back to a package without these patches: it refuses the
whole file otherwise.

## Front camera colours

`tuning/ov5670.yaml` gives the front camera (OV5670) its colours: without it they are
grey and off. White points and colour matrices are the ones the phone vendor used for
this sensor, the white balance leans a little towards daylight. To use it:

    sudo install -Dm644 tuning/ov5670.yaml /etc/libcamera/ipa/softisp/ov5670.yaml

Delete that file to go back. Restart the phone after installing or removing it.

## Install and undo

Install, from the folder with the three files:

    sudo apk add --allow-untrusted ./libcamera-99990.8.0-r103.apk ./libcamera-ipa-99990.8.0-r103.apk ./libcamera-tools-99990.8.0-r103.apk && sudo apk add libcamera libcamera-ipa libcamera-tools

Go back to Nura's:

    sudo apk add libcamera=99990.8.0-r1 libcamera-ipa=99990.8.0-r1 libcamera-tools=99990.8.0-r1 && sudo apk add libcamera libcamera-ipa libcamera-tools
