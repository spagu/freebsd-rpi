# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Staging of the two file systems of the image.  Sourced by build-image.sh,
# never run.  Uses dir (release cache), repo (repository root) and the
# variables of components.conf and releaseSet.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# stageRoot ROOT: base system, settings, modules, firmware, users, licences.
stageRoot() {
	pkgRootPrepare "$dir" "$1"
	# shellcheck disable=SC2086 # one word per package
	pkgFor "$dir" -r "$1" install -r FreeBSD-base $basePackages
	install -m 0644 "$repo/files/fstab" "$1/etc/fstab"
	install -m 0644 "$repo/files/rc.conf" "$1/etc/rc.conf"
	install -m 0644 "$repo/files/loader.conf" "$1/boot/loader.conf"
	# Board detection and module sets: rc script plus its library.
	mkdir -p "$1/etc/rc.d" "$1/usr/local/share/freebsd-rpi"
	install -m 0555 "$repo/files/rc.d/rpi_modules" "$1/etc/rc.d/rpi_modules"
	install -m 0444 "$repo/files/rpi_boards.sh" "$1/usr/local/share/freebsd-rpi/boards.sh"
	# Wi-Fi from wifi.conf on the FAT partition, before netif.
	install -m 0555 "$repo/files/rc.d/rpi_wifi" "$1/etc/rc.d/rpi_wifi"
	install -m 0444 "$repo/files/rpi_wifi.sh" "$1/usr/local/share/freebsd-rpi/wifi.sh"
	mkdir -p "$1/boot/efi" "$1/boot/modules" "$1/boot/firmware" "$1/usr/local/share/rpibt/firmware"
	install -m 0555 "$dir"/modules/*.ko "$1/boot/modules/"
	install -m 0444 "$dir"/firmware/* "$1/boot/firmware/"
	install -m 0444 "$dir"/firmware-bt/* "$1/usr/local/share/rpibt/firmware/"
	kldxref "$1/boot/modules"
	stagePkgRepo "$1"
	stageUpdateTool "$1"
	# Same accounts as the stock FreeBSD RPI image: change both passwords.
	echo root | pw -R "$1" usermod root -h 0
	pw -R "$1" useradd freebsd -m -G wheel -s /bin/sh -c "FreeBSD user"
	echo freebsd | pw -R "$1" usermod freebsd -h 0
	mkdir -p "$1/usr/share/doc/freebsd-rpi"
	cp -R "$repo/licences" "$1/usr/share/doc/freebsd-rpi/licences"
}

# stageBoot ROOT BOOT: the FAT partition: Raspberry Pi firmware, u-boot,
# Pi 5 UEFI firmware, the FreeBSD loader, config.txt, the Wi-Fi settings
# template wifi.conf and the licences.
stageBoot() {
	fw=$dir/boot/usr/local/share/rpi-firmware
	mkdir -p "$2/overlays" "$2/EFI/BOOT"
	for f in $firmwareFiles; do
		install -m 0644 "$fw/$f" "$2/$f"
	done
	for f in $firmwareOverlays; do
		install -m 0644 "$fw/overlays/$f" "$2/overlays/$f"
	done
	install -m 0644 "$dir/boot/usr/local/share/u-boot/u-boot-rpi-arm64/u-boot.bin" "$2/u-boot.bin"
	# The Pi 5 takes RPI_EFI.fd and the device tree of the same UEFI release.
	install -m 0644 "$dir/uefi/files/RPI_EFI.fd" "$2/RPI_EFI.fd"
	install -m 0644 "$dir/uefi/files/bcm2712-rpi-5-b.dtb" "$2/bcm2712-rpi-5-b.dtb"
	install -m 0644 "$1/boot/loader.efi" "$2/EFI/BOOT/bootaa64.efi"
	install -m 0644 "$repo/files/config.txt" "$2/config.txt"
	install -m 0644 "$repo/files/wifi.conf" "$2/wifi.conf"
	cp -R "$repo/licences" "$2/licences"
}
