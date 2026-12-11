# Backlog

One row = one session. Size S/M/L, model.

- Licences: read the terms of the Raspberry Pi firmware, `u-boot`, the Pi 5 UEFI firmware and the Wi-Fi/Bluetooth firmware; create `licences/<component>/LICENCE` and `licences/README.md` (files, version, source URL, licence, date) and a check script that fails on a file without an entry, with host tests. M, Opus
- Hand-made universal card: stock 15.1 RPI image plus `RPI_EFI.fd` and a sectioned `config.txt`, boot it on the Pi 5, Pi 4, Zero 2 W and Pi 3 B. M, Sonnet
- `rc.d/rpi_modules`: board detection and module sets, moved from the site's `install.sh`, with host tests. M, Sonnet
- First real build of 15.1 on a FreeBSD host with `docs/BUILD.md`: run fetch, modules (Pi 5), image; fix what breaks (pkg flags for a foreign ABI, `pkg fetch -o` layout, `makefs`/`mkimg` options, `kldxref` on arm64 modules); boot the image on all boards. L, Opus
- Pin driver repositories to release tags in `scripts/components.conf` once each has one, and check source archives by SHA-256. S, Sonnet
- Package repository for 15.1 aarch64: module packages from the driver repositories into `FreeBSD:15:aarch64/kmods_1`, userland packages into `FreeBSD:15:aarch64`; build host, layout, signing, the release as a build parameter. L, Opus
- Release 15.1: image, SHA-256, download page on the site. S, Sonnet
- FreeBSD 15.2: rebuild modules against 15.2 into `kmods_2`, image for 15.2, boot on all boards, release. M, Sonnet
- FreeBSD 16.0: check the driver repositories build against 16 (KPI changes), `FreeBSD:16:aarch64` repository and `kmods_0`, image, boot on all boards, release. L, Opus
- Zero 2 W USB device mode (serial console or network over the OTG port) as an option in the image. S, Sonnet
