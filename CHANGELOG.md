# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- README with the design of one image for the Pi 3 B, Pi 4, Pi 400, Zero 2 W and Pi 5; backlog.
- Licence rule: every third-party file in the repository and the image comes with its description and full licence text (`licences/`), copied to the FAT partition and to `/usr/share/doc/freebsd-rpi/licences/`.
- Pi 5 firmware honours the `[pi5]` section of `config.txt` (owner, on the test Pi 5).
- Release plan: package repository and image for FreeBSD 15.1, then 15.2, then 16.0; modules per minor release (`kmods_<minor>`), userland per major ABI.
- Build scripts: `scripts/fetch.sh` (pkgbase, rpi-firmware, u-boot, Pi 5 UEFI v0.3 with its SHA-256), `scripts/build-modules.sh` (driver modules against `FreeBSD-src-sys` of the release, Wi-Fi and Bluetooth firmware), `scripts/build-image.sh` (licence check, root and FAT staging, `makefs`, `mkimg`, SHA-256); pins in `scripts/components.conf`.
- One `files/config.txt` for every board (`[pi3]`, `[pi02]`, `[pi4]` through u-boot, `[pi5]` through UEFI), `files/fstab`, `files/rc.conf`, `files/loader.conf`.
- `docs/BUILD.md`: full build instructions and where each part comes from; Makefile (`fetch`, `modules`, `image`, `test`, `lint`); host tests in `tests/` with stub commands.
- Option `USB_DEVICE=off|serial|net|serialnet` of the image (`make image`, `scripts/lib/usbdevice.sh`): Zero 2 W USB device mode through the `dwc2` overlay in `[pi02]`, `hw.usb.template`, `getty` on `ttyU0`, `ue0` address; host tests in `tests/sh/test_usbdevice.sh`. Not yet tested on a board.
