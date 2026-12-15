<h1 align="center">freebsd-rpi-images</h1>

<p align="center">One small FreeBSD arm64 image for the Raspberry Pi 3 B, Pi 4, Pi 400, Zero 2 W and Pi 5, with the drivers from the freebsd-rpi-* repositories on it. The Pi 2 Model B v1.2 is detected too, as experimental. <b>Pre-release: the full image starts on a Zero 2 W; the other boards and the lite and micro images have not been tried yet.</b></p>

<p align="center">
  <img alt="FreeBSD 15.1, 15.2, 16 arm64" src="https://img.shields.io/badge/FreeBSD-15.1%20%C2%B7%2015.2%20%C2%B7%2016-AB2B28?style=flat-square&labelColor=1f2328&logo=freebsd&logoColor=white">
  <img alt="Raspberry Pi 3 B, 4, Zero 2 W, 5" src="https://img.shields.io/badge/Raspberry%20Pi-3%20B%20%C2%B7%204%20%C2%B7%20Zero%202%20W%20%C2%B7%205-C51A4A?style=flat-square&labelColor=1f2328&logo=raspberrypi&logoColor=white">
  <img alt="Release v15.1-1" src="https://img.shields.io/badge/release-v15.1--1-6E7781?style=flat-square&labelColor=1f2328">
  <img alt="Licence BSD-2-Clause" src="https://img.shields.io/badge/licence-BSD--2--Clause-6E7781?style=flat-square&labelColor=1f2328">
</p>

The stock FreeBSD RPI image boots the Pi 3, Pi 4, Pi 400 and Zero 2 W, but it has no Wi-Fi, Bluetooth, sound or Pi 5 drivers, and it does not boot the Pi 5. The drivers live in separate repositories and are installed afterwards by a script. This repository builds one image that boots every board above and carries those drivers.

Tags: **[M]** measured on a board, **[S]** read in the FreeBSD source tree of the release named (15.1 when none is), **[U]** unverified, with the check named.

## Goals

- One image for all supported boards. No per-board image.
- Minimal: base system without debug files, tests, lib32 or documentation; the first build gave 566 MB written [M], download as `.img.xz`. The lite variant is 51 MiB written [M] (below).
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

All boards read `config.txt` from the first FAT partition. Its conditional sections (`[pi2]`, `[pi3]`, `[pi4]`, `[pi02]`, `[pi5]`) select per board; the Pi 5 firmware honours them **[M]** (owner, on the test Pi 5).

| Board | Firmware path | Hardware description | Then |
| --- | --- | --- | --- |
| Pi 3 B, Pi 4, Pi 400, Zero 2 W, Pi 2 v1.2 (experimental) | `kernel=u-boot.bin` (as the stock image) | device tree | `EFI/BOOT/bootaa64.efi`, the FreeBSD loader |
| Pi 5 | `armstub=RPI_EFI.fd` (UEFI firmware, v0.3 tested) | ACPI | the same loader |

From the loader on, every board runs the same kernel (GENERIC) and the same root file system. Board specific lines move into sections, which also removes a known trap: `dtoverlay=mmc` switches the Zero 2 W Wi-Fi bus off, so it goes under `[pi4]` only.

Open points:

- The licence terms of every component allow redistribution in an image [R: texts and summary in [licences/README.md](licences/README.md)]. The Raspberry Pi firmware may be given away but not sold, and the Wi-Fi and Bluetooth firmware only unmodified for the chips they are for. `u-boot.bin` and the device trees are GPL-2.0, so a published image must come with their sources (see below).
- `device_tree_address` differs between the stock image and the Pi 5 firmware; both must sit inside their sections [U].

## Third-party files and licences

Rule: no third-party file goes into the repository or the image without its description and the full text of its licence. A file copied in alone is a bug.

Components: FreeBSD base, this repository with the driver modules, Raspberry Pi firmware, the PSCI monitor (`armstub8*.bin`), `u-boot.bin`, the Pi 5 UEFI firmware, Wi-Fi and Bluetooth firmware (`licenceComponents` in [scripts/components.conf](scripts/components.conf)). For each:

- `licences/<component>/LICENCE` or `LICENCE.<part>`: the licence texts exactly as the upstream ships them;
- a section in [licences/README.md](licences/README.md): what the files are, the file names, the version or commit, where they come from (URL), the licence name and what it allows;
- lines in [licences/manifest](licences/manifest): which files of the image belong to it.

In the image the same directory is copied twice: to `/boot/efi/licences/` on the FAT partition, next to the firmware files, and to `/usr/share/doc/freebsd-rpi/licences/` on the root file system. `make licences` (`scripts/check-licences.sh`) checks texts and sections; `make licences STAGE=work/15.1` also checks every staged file against the manifest. `build-image.sh` runs both checks and stops on the first gap.

GPL sources: `u-boot.bin` and the device trees are GPL-2.0. A release publishes their source next to the image (U-Boot distfile with the port's patches, the `raspberrypi/linux` commits of the device trees); until then an image is for local use only.

## Driver loading

`/etc/rc.d/rpi_modules` runs at every boot, before `netif` and `bluetooth`. It reads the board model (`hw.fdt.model`, or `smbios.system.product` from `kenv` on the Pi 5) and loads the module set below with `kldload -n`, printing what loaded and what did not. An unrecognised board loads nothing and says so. The logic is in `files/rpi_boards.sh` (installed as `/usr/local/share/freebsd-rpi/boards.sh`), shared with the host tests; it replaces the per-board part of the site's `install.sh`, which only detects the board today.

Settings in `/etc/rc.conf`: `rpi_modules_enable="YES"` (default in the image), `rpi_modules_add="rp1peek"` (extra modules), `rpi_modules_skip="rpiwdog"` (modules left out).

| Board | Modules |
| --- | --- |
| Pi 5 | `cywfm`, `rpi5bt`, `rp1`, `rp1eth`, `rp1gpio`, `rp1iic`, `rp1pwm`, `rp1spi`, `rp1uart`, `rp1fan`, `rpitemp`, `rpifreq`, `rpiwdog`, `rpirng`, `rpigio` |
| Pi 4, Pi 400 | `cywfm`, `ng_h4` Bluetooth, `vchiq` + `bcm2835_audio`, `rpitemp`, `rpipower` |
| Zero 2 W | `cywfm`, `ng_h4` Bluetooth, `rpitemp`, `rpipower` |
| Pi 3 B | as the Zero 2 W, plus `vchiq` + `bcm2835_audio` |
| Pi 2 v1.2 (experimental) | `vchiq` + `bcm2835_audio`, `rpitemp`, `rpipower` |

Bluetooth: the image has `ng_h4`, `hccontrol` and the other base Bluetooth tools, the programs `rpibtprobe`, `rpibtfw`, `rpibtpower`, `rpibtattach` and `rpibtatt` in `/usr/local/sbin`, the start script `/usr/local/etc/rc.d/rpibt` and the manual pages (`man rpibt`). The radio is off until you set `rpibt_enable="YES"` and the `rpibt_*` lines of your board in `/etc/rc.conf`; they are in the [driver README](https://github.com/spagu/freebsd-rpi-drivers/tree/main/drivers/bluetooth). The same programs and script come with the `freebsd-rpi-bt-kmod` package.

The model strings matched are `Raspberry Pi 5 Model B`, `4 Model B`, `400`, `Zero 2 W`, `3 Model B` (a prefix match, so the 3 B+ gets the Pi 3 B set) and `2 Model B Rev 1.2` **[U: read on each board; the Pi 3 B set and the exact rp1 module list are not yet booted]**.

### Pi 2 Model B v1.2 (experimental)

The Pi 2 came in two versions. The v1.2 has the 64-bit BCM2837 of the Pi 3, so this image can run on it: its device tree is on the card, `config.txt` has a `[pi2]` section and `rpi_modules` knows the model string `Raspberry Pi 2 Model B Rev 1.2` (also spelled `rev 1.2`, as in the device tree file). It has no Wi-Fi or Bluetooth, so only sound and the sensor drivers are loaded, and it needs the Ethernet port to be reached. Nobody has booted it yet **[U]**; `rpi_modules` says so on the console.

The v1.1 (BCM2836) is 32-bit and cannot run this image. It needs the [32-bit image](#32-bit-image-for-the-pi-2-model-b-v11-experimental). Neither can the Pi 1, the first Zero or the Zero W: they are ARMv6, which FreeBSD 15 no longer supports. The revision is printed on the board, next to the name.

### 32-bit image for the Pi 2 Model B v1.1 (experimental)

`make vm-image ARCH=armv7` builds `freebsd-rpi-armv7-15.1-<n>.img`: FreeBSD armv7 laid out like the stock GENERICSD image, with the same accounts and settings as the other images and no drivers of ours (they are built for arm64 only). It exists for 15.1 only, because FreeBSD publishes no armv7 base packages for 15.2 yet. The image has been built and its files checked; it has not been booted, neither on a board nor in qemu. FreeBSD's own `FreeBSD-15.2-RELEASE-arm-armv7-GENERICSD.img.xz` boots on this board **[M]**.

## Wi-Fi at the first boot

Every image has `wifi.conf` at the top of the FAT partition. Put `ssid=` and `password=` of your network in it after writing the card and the board joins that network at boot, so a Zero 2 W comes up without a cable or a screen. Details: [docs/BUILD.md](docs/BUILD.md#wi-fi-at-the-first-boot). Works on the full image on a Zero 2 W **[M]**; lite and micro are not tested on a board **[U]**.

## First login

- **Full and armv7 images:** log in on the console as `root` with password `root`, or as `freebsd` with password `freebsd` (group `wheel`; `su` gives root). sshd is on and refuses root, so over ssh use `ssh freebsd@<address>`. To log in with a key instead of the password, paste your public key (the `.pub` file) into `rpi-full/authorized_keys` on the FAT partition before the first boot; it is added for `freebsd` at that boot only (not tested on a board **[U]**). Change both passwords at the first login.
- **Lite and micro images:** the console is a root shell without a password. ssh takes keys only, for root: put your public key in `rpi-lite/authorized_keys` on the FAT partition before the first boot.

Details: [docs/BUILD.md](docs/BUILD.md#first-login).

## Zero 2 W USB device mode (option)

The data micro-USB port of the Zero 2 W can act as a USB device, so the board shows up as a serial port or a network card on a host, with no serial cable. Off by default; on with `make image USB_DEVICE=serial|net|serialnet`.

| `USB_DEVICE` | `hw.usb.template` | Host sees | Zero 2 W side |
| --- | --- | --- | --- |
| `serial` | 3 (modem, CDC ACM) | a serial port | `getty` on `/dev/ttyU0` (umodem) |
| `net` | 1 (CDC Ethernet) | a network card | `ue0`, 192.168.7.2/24 (if_cdce) |
| `serialnet` | 8 (both) | both | both |

The image gets `dtoverlay=dwc2,dr_mode=peripheral` in `[pi02]` of `config.txt` (firmware overlay `dwc2` **[R]** overlays README: `dr_mode` is `host`, `peripheral` or `otg`; the `.dtbo` sets `compatible = "brcm,bcm2835-usb"`, `status = "okay"` and the default `dr_mode = "otg"` **[M]** decoded from the file), `usb_template_load`, `hw.usb.template` and `umodem_load` / `if_cdce_load` in `loader.conf`, a `ttyU0` line in `/etc/ttys`, and `ifconfig_ue0` in `rc.conf`. In FreeBSD 15.1 `dwcotg` reads `dr_mode` from the device tree and `peripheral` selects device mode **[S]** (`dev/usb/controller/dwc_otg_fdt.c`); template numbers are the enum of `dev/usb/usb_ioctl.h` **[S]**; the device side attaches `umodem` (ucom, `ttyU`) and `if_cdce` to the template's interfaces **[S]**. Not tested on a board yet **[U]**: the test Zero 2 W has had no SD card since 2026-12-10, and no host was connected to its data port. In device mode the port is not a host port: a USB Wi-Fi or Ethernet adapter on it stops working. The Pi 4 USB-C port is the same controller in the same overlay **[U]**; it also carries the power, so it stays out of the image until measured.

## Build

Three images are built. The **full image** (`make image`) is the stock-like FreeBSD root on the card with pkg and base upgrades. The **lite image** (`make image-lite`, `make vm-image-lite`) is 51 MiB written, 24 MiB as `.img.xz` **[M]**, not yet booted on a board **[U]**: the GENERIC kernel, `/rescue` plus sshd, wpa_supplicant and ntpd, our drivers and firmware, in a compressed memory root loaded from the FAT partition; settings (`lite.conf`, Wi-Fi, ssh keys) are plain files on the FAT partition. It has no pkg, no man pages, no compiler and no Bluetooth firmware, nothing written on the board survives a reboot, and it is updated by replacing the image or the kernel and root files on the FAT partition. The **micro image** (`make image-micro`, `make vm-image-micro`) is the lite image for the smallest download, 13.7 MiB as `.img.xz` and 65 MiB written **[M]**: no `/rescue` and no ntpd, a short list of ordinary programs instead, the root not compressed on the card. Lite and micro boot in qemu up to an ssh login **[M]**; neither has been booted on a board **[U]**. Details and what is unverified: [docs/BUILD.md](docs/BUILD.md#lite-image).

Full instructions, the source of every part and the hosts needed: [docs/BUILD.md](docs/BUILD.md).

```sh
make fetch RELEASE=15.1      # pkgbase, rpi-firmware, u-boot, Pi 5 UEFI into cache/15.1
make modules RELEASE=15.1    # driver modules against FreeBSD-src-sys 15.1 (arm64 host)
# RELEASE_BUILD=1 make modules RELEASE=15.1   stops on a driver ref without a SHA-256
make packages RELEASE=15.1   # driver packages built from the ports overlay (FreeBSD host)
make repo RELEASE=15.1       # SIGNING_KEY=file: signed pkg tree, out/pkg-repo-<arch>.tar.gz
make vm-packages RELEASE=15.1 # the same for the Pi in the FreeBSD VM
make publish TAG=pkg-20261211 # by hand: merge, upload to the site release, start its deploy
make image RELEASE=15.1      # out/freebsd-rpi-15.1-1.img and its SHA-256 (root)
make image-lite RELEASE=15.1 # lite image; make image-micro: the micro image (vm-image-lite, vm-image-micro in the VM)
make release-images TAG=v15.1-1 # by hand: out/freebsd-rpi-*.img.xz and SHA-256 files to the GitHub release (pre-release)
make test lint               # host tests and shellcheck
```

No FreeBSD machine? On Linux or macOS with docker, `make vm-image RELEASE=15.1` runs the same three steps in a FreeBSD arm64 VM under qemu and leaves `out/freebsd-rpi-15.1-1.img` and its SHA-256 on the host (slow on x86-64, where qemu emulates aarch64; on an Apple silicon Mac it runs natively with HVF after `brew install qemu xz` **[U]**, later runs reuse the VM disk and cache in `./vm`); `make vm-shell` opens a root shell in it. Knobs (`VM_CPUS`, `VM_MEM`, `VM_DISK_GB`, `VM_RELEASE`, `USB_DEVICE`, `RELEASE_BUILD`): [docs/BUILD.md](docs/BUILD.md#build-on-linux-or-macos-with-a-freebsd-vm).

The image is assembled with `makefs` and `mkimg`, which are not architecture bound. CI runs cost minutes: images are built on a tag, not on every push.

## Driver updates

`freebsd-rpi-check` on the full image shows what works on the board: one line per function, `ok`, `look` (try it by hand), `none` or `FAIL`. On a Pi 5 a function whose module is not loaded (`CPU frequency`: `rpifreq`, `GPIO`: `rp1gpio`, `UART`: `rp1uart`) says `none` and names the module. For any other FreeBSD card: `ssh root@board sh -s < files/freebsd-rpi-check`.

The image trusts one signed pkg repository (`/usr/local/etc/pkg/repos/freebsd-rpi.conf`, default `https://freebsd.tradik.com/m/ports/FreeBSD:15:aarch64/kmods_1`, set with `PKG_REPO_URL` at build time). `freebsd-rpi-update` upgrades only the `freebsd-rpi-*-kmod` packages (one per driver repository), `-n` for a dry run, `-l` to list; see [docs/BUILD.md](docs/BUILD.md) and `freebsd-rpi-update(8)`.

### After a base upgrade: the loader

The board starts the FreeBSD loader from the FAT partition (`EFI/BOOT/bootaa64.efi`, on armv7 `bootarm.efi`). A base upgrade replaces `/boot/loader.efi` and `/boot/lua`, not that copy. When the two are far apart, every boot prints `BOOT LOADER IS TOO OLD. PLEASE UPGRADE.` The board still boots. After each base upgrade:

```sh
freebsd-rpi-check | grep 'Boot loader'   # look: the copy on the FAT partition differs
freebsd-rpi-update -n -b                 # says what would be replaced
freebsd-rpi-update -b                    # replaces it, then reboot
```

`-b` is never run for you. It keeps the old loader beside the new one as `bootaa64.old`, writes the new one as `bootaa64.new`, compares it with `/boot/loader.efi` and only then renames it; a copy that differs is removed and the old loader stays. The FAT partition is looked for on `/boot/efi` and `/boot/msdos` (stock images). If the board does not start afterwards, put the card in another computer and copy `bootaa64.old` over `bootaa64.efi` in `EFI/BOOT`. Not run on a board yet **[U]**.

## Ports

The driver packages are built from FreeBSD ports. The ports are in [spagu/freebsd-ports](https://github.com/spagu/freebsd-ports), which also says how to build them yourself. [scripts/ports.conf](scripts/ports.conf) names the commit this repository builds from. More: [docs/BUILD.md](docs/BUILD.md#package-repository-and-driver-updates).

## Releases

The images are on the [releases page](https://github.com/spagu/freebsd-rpi-images/releases) of this repository: `freebsd-rpi-<release>-<n>.img.xz` (full), `freebsd-rpi-lite-...` and `freebsd-rpi-micro-...`, each with its SHA-256. The first release is `v15.1-1`. It also holds the 15.2 images and the armv7 one. The release holds only the latest build of each image. Images of FreeBSD 16.0 (snapshots of CURRENT, without the audio and RP1 drivers, never booted) are in the pre-release `v16.0-1`. The full 15.1 image (build 9) boots on a Zero 2 W: it joins Wi-Fi from `wifi.conf`, grows the root to the card, loads all 26 modules at 1.0.0 and `freebsd-rpi-check` reports no FAIL **[M]**. The other images are not tested on a board **[U]**; the armv7 image has never been booted. `make release-images TAG=...` attaches the files of `out/`.

## Related

- Site: https://freebsd.tradik.com/rpi/
- Drivers: [spagu/freebsd-rpi-drivers](https://github.com/spagu/freebsd-rpi-drivers) (Wi-Fi, Bluetooth, audio, SoC, RP1, fan).

## Support

The images are free to use. Sponsors are welcome: [buymeacoffee.com/spagu](https://buymeacoffee.com/spagu) and [thanks.dev/spagu](https://thanks.dev/spagu).

## Licence

BSD 2-Clause, see [LICENSE](LICENSE).
