# Licences of the files in the image

Each third-party component of the image has a directory here with its licence texts, copied unchanged from the upstream source named below. The image carries this directory twice: `/boot/efi/licences/` on the FAT partition and `/usr/share/doc/freebsd-rpi/licences/` on the root file system.

[manifest](manifest) maps every file of the FAT partition, `/boot/modules`, `/boot/firmware` and `/usr/local/share/rpibt/firmware` to its component. `scripts/check-licences.sh [STAGE]` fails when a component has no text or no section here, or when a staged file has no line in the manifest. `build-image.sh` runs the same check.

The summaries below are a reading of the texts, not legal advice. The texts decide. Texts taken on 2026-12-11.

## FreeBSD base system: `licences/freebsd/`

- Files: the root file system (pkgbase `FreeBSD-set-minimal`, `FreeBSD-kernel-generic`, `FreeBSD-ssh`, `FreeBSD-ntp`, `FreeBSD-bsdconfig`) and the loader on the FAT partition (`EFI/BOOT/bootaa64.efi`).
- Version: the release being built, 15.1 for this text.
- Source: `COPYRIGHT` of `freebsd/freebsd-src`, tag `release/15.1.0`, https://github.com/freebsd/freebsd-src/blob/release/15.1.0/COPYRIGHT. The same file is `/COPYRIGHT` in the root file system.
- Licence: BSD-2-Clause for the FreeBSD project's own code; parts under other licences say so in their files, as `COPYRIGHT` explains. `LICENCE`.

## This repository and the driver modules: `licences/freebsd-rpi/`

- Files: `config.txt` on the FAT partition; the modules in `/boot/modules`, built from `spagu/freebsd-rpi-{wifi,bt,audio,soc,rp1,fan}`.
- Source: `LICENSE` of this repository; each driver repository has the same BSD-2-Clause text with the same holder.
- Licence: BSD-2-Clause. `LICENCE`.

## Raspberry Pi firmware: `licences/rpi-firmware/`

- Files: `bootcode.bin`, `start*.elf`, `fixup*.dat`, the device trees `bcm2710-*.dtb` and `bcm2711-*.dtb`, and the overlays in `overlays/`.
- Version: port `sysutils/rpi-firmware` 1.20260521.g20260521, `raspberrypi/firmware` commit `09267f5354d40519d82fbd2193b9e211ec304055` (2026-05-21).
- Source: https://github.com/raspberrypi/firmware/tree/09267f5354d40519d82fbd2193b9e211ec304055/boot, files `LICENCE.broadcom` and `COPYING.linux`.
- Licence:
  - firmware (`bootcode.bin`, `start*.elf`, `fixup*.dat`): Broadcom/Raspberry Pi binary licence, `LICENCE.broadcom`. Redistribution in binary form, unmodified, with the notice; use only with a Raspberry Pi device. The port marks it `no-dist-sell no-pkg-sell`: the image may be given away, not sold.
  - device trees and overlays: GPL-2.0, `LICENCE.gpl-2.0` (`COPYING.linux` of the same commit). Their source is the `raspberrypi/linux` tree at commit `e165a3e0c5c6729d077c30c6d720c029d688d99d`, recorded in `extra/git_hash` of this firmware commit; see "GPL sources" below.

## PSCI monitor of the Pi 3 B and Zero 2 W: `licences/rpi-armstub/`

- Files: `armstub8.bin`, `armstub8-gic.bin`, built by the `sysutils/rpi-firmware` port from `pscimon.S` and `fdtpatch.c`.
- Version: `freebsd/rpi3-psci-monitor` commit `558620cbecacf5182ae9bc5d44e448586f5cc425` (2020-01-05).
- Source: https://github.com/freebsd/rpi3-psci-monitor/tree/558620cbecacf5182ae9bc5d44e448586f5cc425. The repository has no licence file; the texts are the licence headers of the two source files, unchanged.
- Licence: BSD-3-Clause (`pscimon.S`, Raspberry Pi (Trading) Ltd., Stephen Warren, Oleksandr Tymoshenko), `LICENCE.pscimon`; BSD-2-Clause (`fdtpatch.c`, Oleksandr Tymoshenko), `LICENCE.fdtpatch`.

## u-boot: `licences/u-boot/`

- Files: `u-boot.bin` (Pi 3 B, Pi 4, Pi 400, Zero 2 W).
- armv7 image: `u-boot.bin` is from port `sysutils/u-boot-rpi2` (U-Boot 2025.04) and the firmware from `sysutils/rpi-firmware` 1.20230405, the versions of the armv7 `latest` package repository; same licences.
- Version: port `sysutils/u-boot-rpi-arm64`, U-Boot v2026.10 with the port's patches and `rpi_arm64_fragment`.
- Source: https://github.com/u-boot/u-boot/tree/v2026.10/Licenses, files `README` and `gpl-2.0.txt`; distfile `u-boot-v2026.10.tar.bz2` (SHA-256 `3f856da3cbbc93af51ff95fde18588a348b4a26723b01d9841e999d988481015`, from the port's `distinfo`).
- Licence: GPL-2.0-or-later for U-Boot as a whole, files under other licences as listed in `Licenses/README`. `LICENCE.README`, `LICENCE.gpl-2.0`. See "GPL sources".

## Pi 5 UEFI firmware: `licences/rpi5-uefi/`

- Files: `RPI_EFI.fd` and `bcm2712-rpi-5-b.dtb`.
- Version: `worproject/rpi5-uefi` release v0.3, `RPi5_UEFI_Release_v0.3.zip` (SHA-256 in `scripts/components.conf`). Submodules at v0.3: `edk2` `eca8aaebb3ec6e4707a8e5765dd372feb5bbee6e`, `edk2-platforms` `8e1779b538bcc1e6dc68d7df625394f933651d7a`, `arm-trusted-firmware` `682607fbd775e37fb5631508434dab9e60220c9a`, `edk2-non-osi` `1f4d7849f2344aa770f4de5224188654ae5b0e50`.
- Source: the README of `worproject/rpi5-uefi` v0.3 ("Licenses"); `License.txt` of `worproject/edk2` at the commit above (the one of `edk2-platforms` is the same text); `docs/license.rst` of `worproject/arm-trusted-firmware` at the commit above; for the device tree, `boot/COPYING.linux` of `raspberrypi/firmware` commit `1e403e23baab5673f0494a200f57cd01287d5b1a`, the commit the release workflow downloads `bcm2712-rpi-5-b.dtb` from.
- Licence:
  - EDK2 parts: BSD-2-Clause-Patent, `LICENCE.edk2`.
  - TF-A (BL31 built from source by `build.sh`, `TFA_BUILD_ARTIFACTS`): BSD-3-Clause, `LICENCE.tf-a`.
  - `bcm2712-rpi-5-b.dtb`: GPL-2.0, `LICENCE.gpl-2.0`; source `raspberrypi/linux` commit `59da6c10090f413cc66bf41a7bab77d361781eda` (`extra/git_hash` of firmware commit `1e403e23`). See "GPL sources".
  - Whether the release build takes any binary from `edk2-non-osi` is [U]: `RPi5.dsc` falls back to a checked-in BL31 only without `TFA_BUILD_ARTIFACTS`, and `build.sh` sets it [R]. Check: list the `edk2-non-osi` paths in the build log of a v0.3 build.

## Wi-Fi firmware: `licences/wifi-firmware/`

- Files: `/boot/firmware/brcmfmac*` (code, NVRAM and regulatory files of the CYW43455, CYW43456, 43436s and 43430 chips).
- Version: `RPi-Distro/firmware-nonfree` commit `b1833f18a816cf8fd73ca86e27f9eecea11bf991`, as pinned in `drivers/wifi/tools/firmware.list` of `spagu/freebsd-rpi-drivers`; the list also holds the SHA-256 of every file.
- Source: `firmware/LICENCE.cypress` and `firmware/LICENCE.synaptics` of `drivers/wifi` in `spagu/freebsd-rpi-drivers` tag `v1.0.0`, copied word for word from `debian/copyright` of the commit above (`drivers/wifi/firmware/README.md` maps each file to its licence).
- Licence: Cypress and Synaptics end user licence agreements, `LICENCE.cypress`, `LICENCE.synaptics`. Redistribution in object code form only, unmodified, only for use with the licensor's chips; no reverse engineering.

## Bluetooth firmware: `licences/bt-firmware/`

- Files: `/usr/local/share/rpibt/firmware/*.hcd` (and the licence file the fetch script installs beside them).
- Version: `RPi-Distro/bluez-firmware` commit `924fde7d1f0613d796e4512ac44ac33e4b91c4e3`, as pinned in `drivers/bluetooth/tools/firmware.list` of `spagu/freebsd-rpi-drivers`.
- Source: `firmware/LICENCE.cypress` of `drivers/bluetooth` in `spagu/freebsd-rpi-drivers` tag `v1.0.0`, copied word for word from `debian/copyright` of the commit above.
- Licence: Cypress end user licence agreement, `LICENCE.cypress`. Same terms as the Wi-Fi firmware.

## GPL sources

`u-boot.bin` and the device trees are GPL-2.0 binaries. Whoever hands out the image must also offer their complete source (GPL-2.0 section 3). The release of an image therefore publishes, next to the image: the U-Boot distfile with the port's patches and fragment, and the source archives of the two `raspberrypi/linux` commits above (device trees). Until a release does that, an image may only be used locally, not distributed.
