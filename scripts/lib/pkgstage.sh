#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Staging of one driver package.  Sourced, never run.  Uses dir (release
# cache), repo (repository root) and pkgLicences / driverSkip (components.conf).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# Firmware sits in the package of the driver repository that fetches it: it
# is versioned with the driver that needs it, and one package per repository
# keeps a file owned by exactly one package (no conflicts on upgrade).
# pkgFirmware REPOSITORY: "cacheSubdir targetDir" lines of its firmware.
pkgFirmware() {
	case $1 in
	freebsd-rpi-wifi) echo "firmware /boot/firmware" ;;
	freebsd-rpi-bt) echo "firmware-bt /usr/local/share/rpibt/firmware" ;;
	esac
}

# pkgLicenceField REPOSITORY N: field N of the repository's pkgLicences row.
pkgLicenceField() {
	echo "$pkgLicences" | while read -r plRepo plComp plLic; do
		[ "$plRepo" = "$1" ] || continue
		if [ "$2" = 1 ]; then echo "$plComp"; else echo "$plLic"; fi
	done
}

# stagePackage REPOSITORY ROOT FILELIST: copy modules, firmware and licence
# texts of REPOSITORY under ROOT; write the absolute paths to FILELIST.
stagePackage() {
	spName=$(pkgNameOf "$1")
	: > "$3"
	mkdir -p "$2/boot/modules"
	while read -r spRepo spKo; do
		[ "$spRepo" = "$1" ] || continue
		install -m 0555 "$dir/modules/$spKo" "$2/boot/modules/$spKo"
		echo "/boot/modules/$spKo" >> "$3"
	done < "$dir/modules.map"
	[ -s "$3" ] || return 1
	pkgFirmware "$1" | while read -r spSub spTarget; do
		mkdir -p "$2$spTarget"
		for spFile in "$dir/$spSub"/*; do
			install -m 0444 "$spFile" "$2$spTarget/$(basename "$spFile")"
			echo "$spTarget/$(basename "$spFile")" >> "$3"
		done
	done
	for spComp in $(pkgLicenceField "$1" 1 | tr ',' ' '); do
		spDst=/usr/local/share/licenses/$spName/$spComp
		mkdir -p "$2$spDst"
		for spFile in "$repo/licences/$spComp"/LICENCE*; do
			install -m 0444 "$spFile" "$2$spDst/$(basename "$spFile")"
			echo "$spDst/$(basename "$spFile")" >> "$3"
		done
	done
}
