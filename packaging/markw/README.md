# Linux 7.4 for the Xiaomi Redmi 4 Prime (markw)

Linux 7.4 with the msm8953-mainline patches, rebased from
`barni2000/7.3/develop`. Unofficial and lightly tested.

## Status

Checked on one Redmi 4 Prime (Atmel touchscreen) running Nura:

- Reported working by the user: boot, Wi-Fi, battery indicator
- Detected by the kernel: touchscreen, haptics, sound card, headset jack,
  CPU frequency scaling (652 MHz to 2.0 GHz)
- Sleep: 16 of 16 short s2idle cycles over two boots (11 on r1, 5 on r2),
  woken by the RTC and by the power key. On r3, one night of 6 h 52 min without
  a wakeup, with the battery going from 96% to 87%
- r2 (Clang, CFI, hardening): boots with no CFI, usercopy or fortify reports
- r3 (rear camera): lens actuator driver, crop rectangles, and dma-buf memory
  from the system heap, as full size photos do not fit in the 32 MB CMA area.
  On the phone the lens follows its control and focuses from the background to
  close objects, and photos of 4200x3120 work. libcamera 0.8.0 has no autofocus
  for this camera, so focus is manual
- The actuator driver is for O-Film camera modules. Others are left alone: their
  cameras should work, without focus control
- r4 (cameras): the front camera no longer turns black at 1920x1080 (wrong gain
  format in that sensor mode), and the exposure times of the rear camera are
  right. On the phone both cameras work at 1920x1080
- r5 (from other msm8953 phones): the rear LED works as a torch (`white:flash`,
  at most 50 mA per channel), and hardware video decoding gets to the end of a
  stream. On the phone 10 of 10 H.264 test clips decoded completely, at 720p and
  1080p. The notification LED driver no longer writes to the chip while it is
  off. The hardware video encoder is not tested: it hangs on a similar phone
- r8: built with Clang 23.1.8 and ThinLTO. On the phone it is as fast as r5.
  KFENCE looks for memory errors at a low rate, and hibernation, kexec, the old
  BSD terminals and the automatic loading of line disciplines are off.
  A lost I2C transfer no longer blocks its driver for 15 seconds: when the
  display started before the touchscreen, the boot waited that long. On the
  phone 6 of 6 boots took 28 to 31 seconds, instead of 41 to 46 for the slow
  ones; only one of the 6 had the order that used to be slow
- r10 (r9 was never published): two drivers did not wait after power-on or
  reset. It was not enough: both the light sensor and the compass still failed
  in one of three boots with those drivers
- r11: the reason. Both sensors only answer while the supply l10 is on, and the
  device tree did not say so: they worked when the motion sensor or the touch
  happened to start first. Shown on the phone by switching l10 off and on again.
  On the phone 4 of 4 boots of r11 on Mobian have all the sensors
- r12: the speaker amplifier was not connected to the codec in the device tree,
  so the kernel kept it on all the time and the codec's switching at boot was
  heard as thumps. Now it is turned on after the line output and off before it.
  r12 itself was only started in the emulator, without sound
- The speaker works on Mobian at 16 bits. With 24 bits, which PipeWire picks by
  itself, it is almost inaudible: `audio.format = "S16LE"` in WirePlumber
- Bluetooth finds other devices; pairing, sound over it, calls and mobile data
  are not checked yet

## Differences from the upstream fork

- `atmel,maxtouch` is enabled in the device tree and the FocalTech node is
  removed. Only use this on units with the Atmel controller (EBBG panel).
- `s5k2xx` and `sr556` are adapted to the 7.4 v4l2 pad operations.
- Sleep (s2idle) fixes from
  [omarchy-mobile-markw](https://github.com/Ganasa18/omarchy-mobile-markw):
  deferred USB role notifications and debounced role changes, I2C transfers
  refused while suspended, and two `pmi8994_fg` fixes. Without them a Redmi 4
  Prime froze on its first sleep.
- Torch driver by Kostiantyn Andriiuk, from
  [postmarketos-xiaomi-vince](https://github.com/kotXio/postmarketos-xiaomi-vince).
  Venus and aw2013 fixes by Dimitris Vagiakakos, from
  [mi-max2-oxygen-msm8953-nura-drivers](https://github.com/sv1sjp/mi-max2-oxygen-msm8953-nura-drivers).
- `packaging/markw` holds the config and the build script. The config comes
  from the Nura 7.1.3 package, updated to 7.4 and built with Clang and kernel
  CFI, without BTF. On top of it, MGLRU, Landlock, `FORTIFY_SOURCE`, hardened
  usercopy, slab and list hardening, zeroed stack variables and kernel stack
  offset randomization are enabled.

## Build

Needs Clang and LLD 19.1.3 or later. `LLVM` picks the version, as in
`Documentation/kbuild/llvm.rst`:

    LLVM=-23 packaging/markw/build.sh ../out-markw

The packages are built with Clang 23.1.8 from the LLVM project's own release,
which `packaging/markw/ci/install-tools.sh` downloads. The link with ThinLTO
takes a few minutes.

`packaging/markw/deb.sh ../out-markw` then packs the same kernel for Mobian.

## Automatic builds

`.github/workflows/markw.yml` looks for a new 7.4.y release every day. It
merges it with this branch, builds it, starts it in QEMU, loads the modules
the phone uses, tests sleep, and publishes the packages for Nura (`.apk`) and
Mobian (`.deb`) as a pre-release. The
source of each one is its tag, for example `v7.4.1-markw-r0`: this branch, plus
one commit with the changes of the stable release. The branch does not change.

- These are **test versions**: QEMU has none of the hardware of the phone
- If the merge conflicts, or the build or a test fails, nothing is published
  and the run fails
- *Run workflow* in the Actions tab builds the current state at any time. It
  publishes the result only if asked to
- GitHub turns the schedule off after 60 days without activity

The scripts in `packaging/markw/ci` also work by hand:

    packaging/markw/ci/merge-stable.sh          # commits on the current branch
    packaging/markw/ci/test.py ../out-markw     # after build.sh

## Install

Nura:

    sudo apk add --allow-untrusted ./linux-postmarketos-qcom-msm8953-7.4.0-r8.apk

Mobian from the branch `mobian-markw`, on a microSD:

    sudo apt install ./linux-image-7.4.0-msm8953_7.4.0+r12_arm64.deb

Back up `/boot` and `/usr/lib/modules` first. On Mobian keep the `.deb` of the
kernel that works: lk2nd starts the newest one, and two builds of the same 7.4.y
replace each other. If it does not start, take the card out.
