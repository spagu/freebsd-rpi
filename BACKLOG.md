# Backlog

One row = one session. Size S/M/L, model.

- Licences: read the terms of the Raspberry Pi firmware, `u-boot`, the Pi 5 UEFI firmware and the Wi-Fi/Bluetooth firmware; create `licences/<component>/LICENCE` and `licences/README.md` (files, version, source URL, licence, date) and a check script that fails on a file without an entry, with host tests. M, Opus
- Hand-made universal card: stock 15.1 RPI image plus `RPI_EFI.fd` and a sectioned `config.txt`, boot it on the Pi 5, Pi 4, Zero 2 W and Pi 3 B. M, Sonnet
- `rc.d/rpi_modules`: board detection and module sets, moved from the site's `install.sh`, with host tests. M, Sonnet
- Image build script with pkgbase minimal set, `makefs`, `mkimg`; licences copied to `/boot/efi/licences/` and `/usr/share/doc/freebsd-rpi/licences/`, licence check as a build step; size report. L, Opus
- Module packages for 15.1 aarch64 from the driver repositories (build host, package layout, signing). L, Opus
- Release: image, SHA-256, download page on the site. S, Sonnet
- Zero 2 W USB device mode (serial console or network over the OTG port) as an option in the image. S, Sonnet
