# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed

- `make vm-packages`: the VM image (BASIC-CLOUDINIT) has no `git`, so `build-packages.sh` stopped at once with `missing command: git`; `scripts/vm/guest.sh` installs `git` with `pkg` before the packages step.

### Changed

- The driver packages are built from FreeBSD ports instead of hand-made `pkg create` manifests. Each driver repository owns its port in `ports/<port>/` (branch `ports` in each local checkout, not pushed yet); `scripts/ports.conf` lists repository, commit, path, category, architecture and archive SHA-256, `scripts/assemble-ports.sh` builds the overlay, `scripts/check-ports.sh` checks it against `components.conf`, `scripts/update-port.sh` bumps a port (rewrites `DISTVERSION`, `GH_TAGNAME`, `distinfo`). `build-packages.sh` clones the quarterly ports tree (`portsBranch`), installs the kernel sources and runs `make package` per port for the machine's architecture (`PKG_ARCH`, default `uname -p`). Package names stay `freebsd-rpi-<name>-kmod`.
- Two ABIs: `FreeBSD:15:aarch64` (Pi ports) and `FreeBSD:15:amd64` (laptop ports `acpi_intel_sst-kmod`, `sst-panel`, `intel_rapl-kmod`, ONLY_FOR_ARCHS amd64); the image and `freebsd-rpi-update` stay aarch64-only. `releaseSet` takes the architecture from `PKG_ARCH`.
- `publish-repo.sh` writes `out/pkg-repo-<arch>.tar.gz` (ABI tree and `ports/`) per machine; the new `scripts/publish-release.sh` (`make publish TAG=pkg-<date>`, by hand) merges them with `ports/`, `freebsd-rpi-ports.tar.gz` (+ `.sha256`) and `index.html` into `pkg-repo.tar.gz`, uploads it to the release of `spagu/freebsd-raspberry` and starts its deploy. `index.html` explains the `pkg` repository, which port is for which machine and how to build from the overlay.
- `make vm-packages RELEASE=15.1` builds and signs the Pi packages in the VM; the key (`~/.config/freebsd-rpi/pkg-signing.key` or `PKG_SIGNING_KEY_FILE`) is copied into the VM for that step only.
- `driverRepos` pins `freebsd-rpi-bt`, `-audio` and `-fan` to full commit ids and `freebsd-rpi-soc` to `v0.1.0` (with SHA-256); `freebsd-rpi-rp1` moves from `v0.1.0` to `v0.2.0`, the release its port pins. `build-modules.sh` shares `kernelSources` (`scripts/lib/kernsrc.sh`) with `build-packages.sh` and no longer writes `modules.map` and `versions`.
- `packages.yml` of `spagu/freebsd-raspberry` is removed (separate commit there); the secret `PKG_SIGNING_KEY` there is no longer used.
- Lite image: the firmware variants `config.txt` does not ask for (`liteFirmwareSkip`: `_x`, `_db`, `_cd` of `start*.elf` and `fixup*.dat`) are left out by `liteFirmwareTrim`, which stops the build when `config.txt` selects one. Measured on the second build: 51 MiB `.img` (was 71), 24 MiB `.img.xz` (was 26).
- Lite image: first build measured for 15.1, 71 MiB `.img` and 26 MiB `.img.xz` (README, docs/BUILD.md); above the 10 to 20 MB goal and not yet booted on a board.

### Removed

- `scripts/lib/pkgmanifest.sh`, `pkgstage.sh`, `pkgversion.sh` and `pkgLicences` of `components.conf` (the manifest, staging and snapshot-version code of the old package path).

### Fixed

- Lite image: `litePackages` named `FreeBSD-loader`, which does not exist ("No packages available to install matching 'FreeBSD-loader'"); the loader is in `FreeBSD-bootloader`. All `litePackages` names are now checked against the 15.1 aarch64 `base_release_1` catalogue.
- `make image` and `make image-lite` failed on the second run with "rm: ... Operation not permitted": pkg sets the `schg` flag on base files (`/sbin/init`, `libc.so.7`, `/usr/bin/su`, ...) in the work tree. `removeTree` clears the flag before removing; both build scripts use it.
- Lite image: `liteExtraBins` listed `sbin/mount_tmpfs`, which FreeBSD does not have (`mount -t tmpfs` needs no helper), and lacked `usr/libexec/sshd-session` and `usr/libexec/sshd-auth`, without which sshd accepts no connection. `liteKernelModules` no longer names `ubt` (no such module) and `ng_h4` (ours, already in `/boot/modules`). File and module names are checked against the contents of the 15.1 packages.
- `make vm-image` checks the free space of the host disk before the VM starts (`VM_MIN_FREE_GB`, default 15): a full disk on the Mac killed qemu halfway through the first build.
- `tests/sh/test_pkgbuild.sh` commits with `commit.gpgsign=false`, so a global signing setting no longer asks for a GPG passphrase during `make test`.
- `.img.xz`: `xz -9` on all cores could take more memory than the 8 GB build VM has (the first full build on the M2 died at that step, ssh lost); xz now gets `--memlimit-compress=50%` and uses fewer threads instead.
- `pkg -r ROOT install` failed with "Repository FreeBSD-base cannot be opened" (modules step; the image step makes the same call): pkg looks for the signing keys and the catalogue under ROOT. `pkgRootPrepare` copies `/usr/share/keys/pkgbase-<major>` into ROOT and updates the FreeBSD-base catalogue there; used by `build-modules.sh` and `stageRoot`.

### Fixed

- `make vm-image` on macOS: the repository copy into the VM failed because macOS tags files with `com.apple.provenance`, which FreeBSD's tar cannot restore; both ends of the copy now use `--no-xattrs` (owner, Apple M2).
- `make vm-image` on macOS: `scripts/vm` never reached the VM, because bsdtar matches `--exclude=./vm` anywhere in a path; the copy now names the top-level entries instead of excluding, and stops if `guest.sh` did not arrive.

### Added

- `make release-images TAG=v15.1-1` (`scripts/release-images.sh`, by hand; `-n` only checks): attaches `out/freebsd-rpi-*.img.xz` and their `.sha256` files to the GitHub release of `spagu/freebsd-rpi`, as a pre-release unless `PRERELEASE=0`; each image is checked against its SHA-256 file before the upload. Tests in `tests/sh/test_relimages.sh`.
- Lite image: `make image-lite` (`scripts/build-lite.sh`, `scripts/lib/litestage.sh`, `litefat.sh`), `make vm-image-lite` (`guest.sh` and `vmctl.sh` take a `lite` kind), `out/freebsd-rpi-lite-<release>-<n>.img` and `.img.xz` with SHA-256: one FAT partition with firmware, u-boot, UEFI, loader, GENERIC kernel and a gzip memory root (`/rescue`, sshd, wpa_supplicant, ntpd with their `ldd` libraries, needed kernel modules, our modules and firmware); settings from `rpi-lite/` on the FAT partition (`files/lite/`); sizes printed by the build; `licences/manifest` covers `efi/boot/*` and `efi/rpi-lite/*`; host tests `tests/sh/test_lite.sh`. Not built or booted yet: sizes and boot times are [U].
- Smaller image: the root keeps 5% free space instead of 25% (`ROOT_FREE`), the pkg catalogue and cache are removed before `makefs`, and the build also writes `freebsd-rpi-<release>-<n>.img.xz` with its SHA-256 (`COMPRESS=none` skips it); `scripts/lib/slim.sh`, host tests `tests/sh/test_slim.sh`. First image on an Apple M2: 566 MB with the old 25%.
- `make vm-image`, `make vm-shell`, `make vm-clean` and `scripts/vm/` (Dockerfile, `vm.sh`, `vmctl.sh`, `vmdisk.sh`, `guest.sh`): the whole build in a FreeBSD arm64 VM under qemu, from Linux or macOS with docker. The official `BASIC-CLOUDINIT` VM image is checked against its published `CHECKSUM.SHA256`, an ssh key is injected through a NoCloud seed, the repository is copied in and `fetch`, `modules`, `image` run as root; the image and its SHA-256 come back to `./out`. Disk and cache persist in `./vm`; knobs `VM_RELEASE`, `VM_CPUS`, `VM_MEM`, `VM_DISK_GB`, `VM_SSH_PORT`, `VM_BOOT_WAIT`. Native mode without docker on macOS arm64 (`-accel hvf -cpu host`, Homebrew edk2 firmware, `mkisofs`), KVM on aarch64 Linux, selected by `uname` in `scripts/vm/vmhost.sh` (`VM_MODE`, `VM_FW_DIR`); `sha256Of` falls back to `shasum`. Host tests in `tests/sh/test_vm.sh`; `.dockerignore`.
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
