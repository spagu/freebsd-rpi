# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Driver package repository: `scripts/build-packages.sh` (one `freebsd-rpi-<name>-kmod` package per driver repository with modules, firmware, licence texts, `kldxref` scripts; manifest for `pkg create -M`, versions from tag or `0.0.<date>.g<sha>`), `scripts/publish-repo.sh` (signed `pkg repo` tree and `pkg-repo.tar.gz`, index page with meta tags and GTM placeholder), `scripts/make-signing-key.sh` (RSA 4096, private key outside the repository), `make packages` and `make repo`; `build-modules.sh` records `modules.map` and `versions`.
- Image: `/usr/local/etc/pkg/repos/freebsd-rpi.conf` (URL from `pkgRepoUrl` or `PKG_REPO_URL`, any pkg scheme), public key `files/keys/freebsd-rpi.pub`, `freebsd-rpi-update` and `freebsd-rpi-update(8)` (`-n`, `-l`, exit codes, loaded modules that need a reload).
- Packages are built, signed and published by `packages.yml` of the site repository `spagu/freebsd-raspberry` with these scripts; this repository has no workflow.
- Host tests `test_pkgbuild.sh`, `test_pkgrepo.sh`, `test_update.sh`.
- Licence texts of every component in `licences/` (FreeBSD, this repository and the driver modules, Raspberry Pi firmware, PSCI monitor `armstub8*.bin`, u-boot v2026.10, Pi 5 UEFI v0.3 with EDK2, TF-A and its device tree, Wi-Fi and Bluetooth firmware), `licences/README.md` (files, version or commit, source URL, licence, what it allows; GPL source duty for `u-boot.bin` and the device trees) and `licences/manifest` (image path to component).
- `scripts/check-licences.sh [STAGE]` and `make licences`: texts and sections per component, no stray directory, and every staged firmware, module and FAT file in the manifest; `build-image.sh` runs it after staging. Host tests in `tests/sh/test_licences.sh`.
- Driver repositories are pinned to release tags with the SHA-256 of the source archive (`driverRepos`: `repository ref sha256 targets`; wifi v0.22.20, rp1 v0.1.0); `main` with sha256 `-` warns, and `RELEASE_BUILD=1` makes it an error.
- README with the design of one image for the Pi 3 B, Pi 4, Pi 400, Zero 2 W and Pi 5; backlog.
- Licence rule: every third-party file in the repository and the image comes with its description and full licence text (`licences/`), copied to the FAT partition and to `/usr/share/doc/freebsd-rpi/licences/`.
- Pi 5 firmware honours the `[pi5]` section of `config.txt` (owner, on the test Pi 5).
- Release plan: package repository and image for FreeBSD 15.1, then 15.2, then 16.0; modules per minor release (`kmods_<minor>`), userland per major ABI.
- Build scripts: `scripts/fetch.sh` (pkgbase, rpi-firmware, u-boot, Pi 5 UEFI v0.3 with its SHA-256), `scripts/build-modules.sh` (driver modules against `FreeBSD-src-sys` of the release, Wi-Fi and Bluetooth firmware), `scripts/build-image.sh` (licence check, root and FAT staging, `makefs`, `mkimg`, SHA-256); pins in `scripts/components.conf`.
- One `files/config.txt` for every board (`[pi3]`, `[pi02]`, `[pi4]` through u-boot, `[pi5]` through UEFI), `files/fstab`, `files/rc.conf`, `files/loader.conf`.
- `docs/BUILD.md`: full build instructions and where each part comes from; Makefile (`fetch`, `modules`, `image`, `test`, `lint`); host tests in `tests/` with stub commands.
- `rc.d/rpi_modules` and `files/rpi_boards.sh`: board detection (`hw.fdt.model`, `smbios.system.product` on the Pi 5) and per-board module sets, loaded with `kldload -n` before `netif` and `bluetooth`; knobs `rpi_modules_enable`, `rpi_modules_add`, `rpi_modules_skip`; staged by `stageRoot`; host tests for every board.
- Option `USB_DEVICE=off|serial|net|serialnet` of the image (`make image`, `scripts/lib/usbdevice.sh`): Zero 2 W USB device mode through the `dwc2` overlay in `[pi02]`, `hw.usb.template`, `getty` on `ttyU0`, `ue0` address; host tests in `tests/sh/test_usbdevice.sh`. Not yet tested on a board.
