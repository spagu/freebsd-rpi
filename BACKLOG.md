# Backlog

One row = one session. Size S/M/L, model.

- Hand-made universal card: stock 15.1 RPI image plus `RPI_EFI.fd` and a sectioned `config.txt`, boot it on the Pi 5, Pi 4, Zero 2 W and Pi 3 B. M, Sonnet
- First real build of 15.1 on a FreeBSD host with `docs/BUILD.md`: run fetch, modules (Pi 5), image; fix what breaks (pkg flags for a foreign ABI, `pkg fetch -o` layout, `makefs`/`mkimg` options, `kldxref` on arm64 modules); boot the image on all boards. L, Opus
- Release 15.1: image, SHA-256, download page on the site; `RELEASE_BUILD=1` (every driver repository tagged and pinned); GPL sources next to the image (u-boot v2026.10 distfile with the port's patches and fragment, `raspberrypi/linux` archives of the device-tree commits in `licences/README.md`). S, Sonnet
- FreeBSD 15.2: rebuild modules against 15.2 into `kmods_2`, image for 15.2, boot on all boards, release. M, Sonnet
- FreeBSD 16.0: check the driver repositories build against 16 (KPI changes), `FreeBSD:16:aarch64` repository and `kmods_0`, image, boot on all boards, release. L, Opus
- #1 Zero 2 W USB device mode on the board (option `USB_DEVICE` is in the scripts, untested): Zero 2 W with its own SD card and a host on the data port; `dtoverlay=dwc2,dr_mode=peripheral`, check dwcotg in device mode, `hw.usb.template` 3/1/8, `ttyU0` getty and `ue0` from a FreeBSD host and one other host; restore config.txt; result on #1. S, Sonnet
- Slim, fast-booting image: measure boot time per board (firmware to login), then trim: own pkgbase package list instead of `FreeBSD-set-minimal`, `autoboot_delay` and `beastie_disable` in loader.conf, services off in rc.conf, only the board's modules; size and boot time before and after in docs/BUILD.md. M, Sonnet
- Port for the Pi 5 UEFI firmware: `rpi5` flavor of `sysutils/edk2` or a `sysutils/rpi5-uefi` port built from the worproject sources (TF-A, EDK2, no binary from `edk2-non-osi`), so the image takes `RPI_EFI.fd` from a package like u-boot; patch for the ports tree, filed by the owner. L, Opus
- Optional ZFS image beside the UFS one (same boards, meant for 4 GB+): pool layout, boot environments, root grows at first boot (check `growfs` on ZFS in 15.1), `vfs.zfs.arc_max` for small boards; `build-image.sh` option. M, Opus
- Licences: check that the `rpi5-uefi` v0.3 release build takes no binary from `edk2-non-osi` (build log of a v0.3 build), then drop the [U] in licences/README.md. S, Sonnet
- First real run of the package build on FreeBSD 15.1 aarch64: `make packages repo` with a throwaway key; check that `pkg create -M` takes the manifest (empty checksums, `scripts`), `pkg repo` signs, `pkg -r` installs and `freebsd-rpi-update` works against a `file://` repository on a board; fix what breaks. M, Sonnet
- Driver tag triggers the pkg-repo build: a tag in a driver repository (`freebsd-rpi-wifi` and the others) starts `packages.yml` of spagu/freebsd-raspberry (repository_dispatch from a workflow in each driver repository; needs a token with access to that repository, owner creates it), tag name passed on. S, Sonnet
- Userland packages for `FreeBSD:15:aarch64` (scripts such as `freebsd-rpi-update` and board files as a package) and key rotation (a `freebsd-rpi-keys` package, new key signed in by the old one). M, Opus
- Repository keeps older package versions between releases: `packages.yml` of spagu/freebsd-raspberry fetches the previous `pkg-repo.tar.gz`, adds the new packages, then signs. S, Sonnet
- freebsd-rpi-fan has no local checkout: add the "Install from the freebsd-rpi package repository" README section there (text as in the other driver repositories). S, Sonnet
