<h1 align="center">freebsd-rpi</h1>

<p align="center">One small FreeBSD arm64 image for the Raspberry Pi 3 B, Pi 4, Pi 400, Zero 2 W and Pi 5, with the drivers from the freebsd-rpi-* repositories on it. <b>Design stage: nothing is built yet.</b></p>

<p align="center">
  <img alt="FreeBSD 15.1, 15.2, 16 arm64" src="https://img.shields.io/badge/FreeBSD-15.1%20%C2%B7%2015.2%20%C2%B7%2016-AB2B28?style=flat-square&labelColor=1f2328&logo=freebsd&logoColor=white">
  <img alt="Raspberry Pi 3 B, 4, Zero 2 W, 5" src="https://img.shields.io/badge/Raspberry%20Pi-3%20B%20%C2%B7%204%20%C2%B7%20Zero%202%20W%20%C2%B7%205-C51A4A?style=flat-square&labelColor=1f2328&logo=raspberrypi&logoColor=white">
  <img alt="Status: design" src="https://img.shields.io/badge/status-design-6E7781?style=flat-square&labelColor=1f2328">
  <img alt="Licence BSD-2-Clause" src="https://img.shields.io/badge/licence-BSD--2--Clause-6E7781?style=flat-square&labelColor=1f2328">
</p>

The stock FreeBSD RPI image boots the Pi 3, Pi 4, Pi 400 and Zero 2 W, but it has no Wi-Fi, Bluetooth, sound or Pi 5 drivers, and it does not boot the Pi 5. The drivers live in separate repositories and are installed afterwards by a script. This repository builds one image that boots every board above and carries those drivers.

Tags: **[M]** measured on a board, **[S]** read in the FreeBSD source tree of the release named (15.1 when none is), **[U]** unverified, with the check named.

## Goals

- One image for all supported boards. No per-board image.
- Minimal: base system without debug files, tests, lib32 or documentation; target under 1 GB written [U].
- The drivers of the freebsd-rpi-* repositories installed as modules, loaded for the board found at boot.
- The image file and its SHA-256 published as a release download.

## FreeBSD versions

The repository carries a package repository and an image for each FreeBSD release, in this order: **15.1** first, then **15.2**, then **16.0**. A release is added when the previous one boots on all boards; older ones stay until FreeBSD ends their support.

| Release | pkg ABI | Module repository | Image |
| --- | --- | --- | --- |
| 15.1 | `FreeBSD:15:aarch64` | `FreeBSD:15:aarch64/kmods_1` | `freebsd-rpi-15.1-<n>.img` |
| 15.2 | `FreeBSD:15:aarch64` | `FreeBSD:15:aarch64/kmods_2` | `freebsd-rpi-15.2-<n>.img` |
| 16.0 | `FreeBSD:16:aarch64` | `FreeBSD:16:aarch64/kmods_0` | `freebsd-rpi-16.0-<n>.img` |

Kernel modules are built per minor release, because a module is bound to the kernel it was built against; this follows FreeBSD's own `kmods_*_${VERSION_MINOR}` repositories [U: check `/etc/pkg/FreeBSD.conf` on 15.1]. Userland packages (scripts, firmware files) share one repository per major ABI. Each driver repository is built and booted on every board for each release before its packages go in; a driver that fails on a release is left out of that release and named in its notes.

## How one image can boot all boards

All boards read `config.txt` from the first FAT partition. Its conditional sections (`[pi3]`, `[pi4]`, `[pi02]`, `[pi5]`) select per board; the Pi 5 firmware honours them **[M]** (owner, on the test Pi 5).

| Board | Firmware path | Hardware description | Then |
| --- | --- | --- | --- |
| Pi 3 B, Pi 4, Pi 400, Zero 2 W | `kernel=u-boot.bin` (as the stock image) | device tree | `EFI/BOOT/bootaa64.efi`, the FreeBSD loader |
| Pi 5 | `armstub=RPI_EFI.fd` (UEFI firmware, v0.3 tested) | ACPI | the same loader |

From the loader on, every board runs the same kernel (GENERIC) and the same root file system. Board specific lines move into sections, which also removes a known trap: `dtoverlay=mmc` switches the Zero 2 W Wi-Fi bus off, so it goes under `[pi4]` only.

Open points:

- The licence terms of the Pi 5 UEFI firmware and of the Raspberry Pi firmware files allow redistribution in an image [U: read both licence files]; see the rule below.
- `device_tree_address` differs between the stock image and the Pi 5 firmware; both must sit inside their sections [U].

## Third-party files and licences

Rule: no third-party file goes into the repository or the image without its description and the full text of its licence. A file copied in alone is a bug.

For each component (Raspberry Pi firmware, `u-boot.bin`, the Pi 5 UEFI firmware, Wi-Fi and Bluetooth firmware, FreeBSD base):

- `licences/<component>/LICENCE`: the licence text exactly as the upstream ships it;
- an entry in `licences/README.md`: what the files are, the file names, the version or commit, where they come from (URL), the licence name, and the date taken.

In the image the same directory is copied twice: to `/boot/efi/licences/` on the FAT partition, next to the firmware files, and to `/usr/share/doc/freebsd-rpi/licences/` on the root file system. The build fails when a file in the staging tree has no entry in `licences/README.md`, or an entry has no licence text.

## Driver loading

A first-boot and every-boot `rc.d` script reads the board model (`hw.fdt.model`, or `smbios.system.product` on the Pi 5, as `install.sh` of the site does today) and loads the module set for it. The script replaces the per-board part of `install.sh`, so that logic lives in one place.

| Board | Modules |
| --- | --- |
| Pi 5 | `cywfm`, `rpi5bt`, `rp1*`, `rp1fan`, `rpitemp`, `rpifreq`, `rpiwdog`, `rpirng`, `rpigio` |
| Pi 4, Pi 400 | `cywfm`, `ng_h4` Bluetooth, `vchiq` + `bcm2835_audio`, `rpitemp`, `rpipower` |
| Zero 2 W, Pi 3 B | `cywfm`, `ng_h4` Bluetooth, `rpitemp`, `rpipower`; sound on the Pi 3 B |

## Zero 2 W USB device mode (option)

The data micro-USB port of the Zero 2 W can act as a USB device, so the board shows up as a serial port or a network card on a host, with no serial cable. Off by default; on with `make image USB_DEVICE=serial|net|serialnet`.

| `USB_DEVICE` | `hw.usb.template` | Host sees | Zero 2 W side |
| --- | --- | --- | --- |
| `serial` | 3 (modem, CDC ACM) | a serial port | `getty` on `/dev/ttyU0` (umodem) |
| `net` | 1 (CDC Ethernet) | a network card | `ue0`, 192.168.7.2/24 (if_cdce) |
| `serialnet` | 8 (both) | both | both |

The image gets `dtoverlay=dwc2,dr_mode=peripheral` in `[pi02]` of `config.txt` (firmware overlay `dwc2` **[R]** overlays README: `dr_mode` is `host`, `peripheral` or `otg`; the `.dtbo` sets `compatible = "brcm,bcm2835-usb"`, `status = "okay"` and the default `dr_mode = "otg"` **[M]** decoded from the file), `usb_template_load`, `hw.usb.template` and `umodem_load` / `if_cdce_load` in `loader.conf`, a `ttyU0` line in `/etc/ttys`, and `ifconfig_ue0` in `rc.conf`. In FreeBSD 15.1 `dwcotg` reads `dr_mode` from the device tree and `peripheral` selects device mode **[S]** (`dev/usb/controller/dwc_otg_fdt.c`); template numbers are the enum of `dev/usb/usb_ioctl.h` **[S]**; the device side attaches `umodem` (ucom, `ttyU`) and `if_cdce` to the template's interfaces **[S]**. Not tested on a board yet **[U]**: the test Zero 2 W has had no SD card since 2026-12-10, and no host was connected to its data port. In device mode the port is not a host port: a USB Wi-Fi or Ethernet adapter on it stops working. The Pi 4 USB-C port is the same controller in the same overlay **[U]**; it also carries the power, so it stays out of the image until measured.

## Build

Scripts written, host tests pass, not yet run on a FreeBSD host. Full instructions, the source of every part and the hosts needed: [docs/BUILD.md](docs/BUILD.md).

```sh
make fetch RELEASE=15.1      # pkgbase, rpi-firmware, u-boot, Pi 5 UEFI into cache/15.1
make modules RELEASE=15.1    # driver modules against FreeBSD-src-sys 15.1 (arm64 host)
make image RELEASE=15.1      # out/freebsd-rpi-15.1-1.img and its SHA-256 (root)
make test lint               # host tests and shellcheck
```

The image is assembled with `makefs` and `mkimg`, which are not architecture bound. CI runs cost minutes: images are built on a tag, not on every push.

## Releases

None yet. Images will be published as GitHub Releases of this repository: `freebsd-rpi-<release>-<n>.img.xz` with its SHA-256.

## Related

- Site: https://freebsd.tradik.com/rpi/
- Drivers: freebsd-rpi-wifi, freebsd-rpi-bt, freebsd-rpi-audio, freebsd-rpi-soc, freebsd-rpi-rp1, freebsd-rpi-fan.

## Licence

BSD 2-Clause, see [LICENSE](LICENSE).
