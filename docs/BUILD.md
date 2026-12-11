# Building the image

How the image of one FreeBSD release is built, step by step, and where every file in it comes from. The scripts are written and pass their host tests. No image has been built on a FreeBSD host yet, so every step below is **[U]** until the first build: the check is that step run on a FreeBSD host.

## Overview

```
scripts/fetch.sh RELEASE           cache/RELEASE/   inputs: packages, boot files, UEFI
scripts/build-modules.sh RELEASE   cache/RELEASE/   driver modules and their firmware
scripts/build-image.sh RELEASE N   out/             freebsd-rpi-RELEASE-N.img + .sha256
```

`RELEASE` is one of `15.1`, `15.2`, `16.0` (the table in [scripts/lib/release.sh](../scripts/lib/release.sh)). The same scripts build every release; nothing is copied per release.

The same steps through make:

```sh
make fetch RELEASE=15.1
make modules RELEASE=15.1
make image RELEASE=15.1 BUILD=1
```

## Hosts

| Step | Host | Root |
| --- | --- | --- |
| `fetch.sh` | FreeBSD, any architecture, with `/usr/share/keys/pkgbase-<major>` | no |
| `build-modules.sh` | FreeBSD arm64 (a Pi 5 works), same major release | no |
| `build-image.sh` | FreeBSD, any architecture | yes |

Modules are compiled against the kernel sources of the target release (the `FreeBSD-src-sys` package), not against the host's `/usr/src`, so a 15.1 host can build modules for 15.2. Cross-building modules on amd64 is not tested; the script refuses a non-aarch64 host.

A 15.x host has no pkgbase keys for 16; for 16.0 use a 16 host or copy `/usr/share/keys/pkgbase-16` from the 16.0 release.

## Where each part comes from

All pins are in [scripts/components.conf](../scripts/components.conf).

| Part | Source | Checked by |
| --- | --- | --- |
| Base system: `FreeBSD-set-minimal`, `FreeBSD-kernel-generic`, `FreeBSD-ssh`, `FreeBSD-ntp` | pkgbase, `pkg+https://pkg.FreeBSD.org/FreeBSD:<major>:aarch64/base_release_<minor>` | pkg, signing keys `/usr/share/keys/pkgbase-<major>` |
| Kernel sources for the modules: `FreeBSD-src-sys` | same pkgbase repository | pkg |
| Raspberry Pi firmware (`start*.elf`, `fixup*.dat`, DTBs, overlays) | port `sysutils/rpi-firmware`, `FreeBSD:<major>:aarch64/quarterly` | pkg, keys `/usr/share/keys/pkg` |
| `u-boot.bin` (Pi 3 B, Pi 4, Pi 400, Zero 2 W) | port `sysutils/u-boot-rpi-arm64`, same repository | pkg |
| `RPI_EFI.fd` and `bcm2712-rpi-5-b.dtb` (Pi 5) | `worproject/rpi5-uefi` release v0.3, `RPi5_UEFI_Release_v0.3.zip` | SHA-256 in `components.conf` |
| Driver modules | `spagu/freebsd-rpi-{wifi,bt,audio,soc,rp1,fan}`, source archive at the pinned ref | built from source; archive SHA-256 in `components.conf` |
| Wi-Fi firmware | `tools/fetch-firmware.sh` of freebsd-rpi-wifi, one set per board | SHA-256 in that repository |
| Bluetooth firmware | `tools/fetch-firmware.sh` of freebsd-rpi-bt | SHA-256 in that repository |

`driverRepos` in `components.conf` has one line per repository: `repository ref sha256 make-targets`. A repository with a release tag is pinned to it, and `build-modules.sh` checks the source archive against the SHA-256 (`sha256sum` of `https://github.com/spagu/<repository>/archive/<tag>.tar.gz`); a mismatch stops the build. Pinned now: `freebsd-rpi-wifi` v0.22.20, `freebsd-rpi-rp1` v0.1.0. The others have no tag yet and stay on `main` with sha256 `-`: not checked, not reproducible, and `build-modules.sh` warns. A ref of `main` is not allowed in a release image: `RELEASE_BUILD=1 make modules RELEASE=15.1` stops on any unpinned ref.

## Step 1: fetch

```sh
sh scripts/fetch.sh 15.1
```

1. Writes `cache/15.1/repos/FreeBSD.conf` with two repositories: `FreeBSD-base` (pkgbase of 15.1) and `FreeBSD-ports` (quarterly).
2. `pkg update` with `ABI=FreeBSD:15:aarch64` and `IGNORE_OSVERSION=yes`, its database in `cache/15.1/db`, so the host's own pkg database is never touched.
3. Downloads the base packages into `cache/15.1/pkg` (installed in step 3).
4. Downloads `rpi-firmware` and `u-boot-rpi-arm64` and unpacks them into `cache/15.1/boot/`.
5. Downloads the Pi 5 UEFI archive, checks its SHA-256 and unpacks it into `cache/15.1/uefi/files/`.

## Step 2: modules

```sh
sh scripts/build-modules.sh 15.1
```

1. Installs `FreeBSD-src-sys` of 15.1 into `cache/15.1/src`; `SYSDIR` points there.
2. For each driver repository: downloads the source at its ref and runs its make targets (`module`, `modules` or `all`, listed in `components.conf`). The log of a failed build is `cache/15.1/drivers/<repo>.log`.
3. Copies every `.ko` into `cache/15.1/modules/`, except the diagnostic `rpibtmu` and `rpibtuart`.
4. Wi-Fi firmware for each board (Pi 4, Pi 400, Pi 5, Zero 2 W, Pi 3 B) into `cache/15.1/firmware/` under the names `cywfm` asks for; Bluetooth patch files into `cache/15.1/firmware-bt/`.

## Step 3: image

```sh
sh scripts/build-image.sh 15.1 1
```

1. **Licence check**: every component in `licenceComponents` needs its texts in `licences/<name>/` (`LICENCE` or `LICENCE.<part>`) and a section in `licences/README.md`, and `licences/` holds no other directory, or the build stops. The same check alone: `make licences`.
2. **Root file system** (`work/15.1/root`): pkgbase install with `pkg -r`; `files/fstab`, `files/rc.conf`, `files/loader.conf`; `files/rc.d/rpi_modules` to `/etc/rc.d` (mode 0555) with its library `files/rpi_boards.sh` to `/usr/local/share/freebsd-rpi/boards.sh`; modules to `/boot/modules` (then `kldxref`), Wi-Fi firmware to `/boot/firmware`, Bluetooth firmware to `/usr/local/share/rpibt/firmware`; licences to `/usr/share/doc/freebsd-rpi/licences`.
3. **Accounts**: as in the stock RPI image, `root` with password `root` and `freebsd` (group wheel) with password `freebsd`. Change both at the first login.
4. **FAT partition** (`work/15.1/efi`): firmware files and overlays as the stock image copies them, `u-boot.bin`, `RPI_EFI.fd` with the Pi 5 device tree of the same UEFI release, the FreeBSD loader as `EFI/BOOT/bootaa64.efi`, [files/config.txt](../files/config.txt), and `licences/`.
5. **Staged files**: every file of the FAT partition, `/boot/modules`, `/boot/firmware` and `/usr/local/share/rpibt/firmware` must match a line of [licences/manifest](../licences/manifest); the build lists each file that does not and stops (`make licences STAGE=work/15.1` runs it alone).
6. **File systems**: `makefs -t ffs` (label `rootfs`, 25% free) and `makefs -t msdos` (FAT16, 50 MB, label `EFI`).
7. **Image**: `mkimg` builds a BSD-labelled slice with the UFS partition, then an MBR with the FAT partition first and active, as the stock image. The root grows to the card at first boot (`growfs_enable`).
8. Writes `out/freebsd-rpi-15.1-1.img` and its SHA-256.

## config.txt

One file for every board; the firmware applies a section only on the boards it names.

| Section | Boards | Boot path |
| --- | --- | --- |
| `[pi3]`, `[pi02]`, `[pi4]` | Pi 3 B, Zero 2 W, Pi 4, Pi 400 | `kernel=u-boot.bin`, device tree at `0x4000` |
| `[pi5]` | Pi 5 | `armstub=RPI_EFI.fd`, ACPI |

`dtoverlay=mmc` stays under `[pi4]` only: on a Zero 2 W it switches the Wi-Fi bus off. Whether `[pi3]` also matches the Zero 2 W does not matter, because both sections carry the same lines.

## USB device mode (Zero 2 W)

```sh
make image RELEASE=15.1 USB_DEVICE=serial    # or net, serialnet; default off
```

`scripts/lib/usbdevice.sh` runs after both trees are staged and, for a mode other than `off`:

1. copies `overlays/dwc2.dtbo` from the firmware package to the FAT partition and appends `dtoverlay=dwc2,dr_mode=peripheral` in a `[pi02]` section of `config.txt`, closed by `[all]`;
2. appends to `/boot/loader.conf`: `usb_template_load="YES"`, `hw.usb.template` (`serial` 3, `net` 1, `serialnet` 8), `umodem_load` and/or `if_cdce_load`;
3. for serial: adds `ttyU0 "/usr/libexec/getty 3wire" vt100 on` to `/etc/ttys`; for net: `ifconfig_ue0="inet 192.168.7.2 netmask 255.255.255.0"` in `/etc/rc.conf` (give the host 192.168.7.1/24).

On a running card the same is done by hand: add the overlay line to `config.txt`, the lines above to `loader.conf`, reboot. Check with `dmesg | grep -i dwcotg`, `usbconfig`, `sysctl hw.usb.template`. Untested on a board **[U]**; `ue0` and `ttyU0` are the expected names. With the `dwc2` overlay present in the firmware package **[U]**: the build stops if it is missing.

## Writing the card

```sh
sha256 -c "$(cut -d ' ' -f 1 out/freebsd-rpi-15.1-1.img.sha256)" out/freebsd-rpi-15.1-1.img
dd if=out/freebsd-rpi-15.1-1.img of=/dev/da0 bs=1m conv=sync status=progress
```

`/dev/da0` is an example: check the device name of the card reader first, since `dd` overwrites the device it is given.

## Tests

```sh
make test    # host tests, any POSIX sh: release table, helpers, staging, scripts, config.txt, board detection and module sets (`test_rpi_modules.sh`, stub `sysctl`, `kenv`, `kldload`)
make lint    # shellcheck
```

The tests run the scripts against stub `pkg`, `fetch`, `makefs` and friends: no network, no root, no FreeBSD host. They do not prove that an image boots; that is the board test in the backlog.
