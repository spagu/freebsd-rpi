#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The FAT partition and the image of the lite build, and the size report.
# Sourced by build-lite.sh, never run.  Uses repo and the variables of
# components.conf.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# liteBoot DONOR ROOT BOOT: the loader's files (kernel, lua scripts, defaults,
# loader.conf), the memory root and the settings templates on the FAT
# partition BOOT (stageBoot already put firmware and loader there).  The root
# is boot/mfsroot.gz, or boot/mfsroot as it is when liteRootPack is none; the
# loader finds either under the name /boot/mfsroot.
liteBoot() {
	mkdir -p "$3/boot/kernel" "$3/rpi-lite"
	cp "$1/boot/kernel/kernel" "$3/boot/kernel/kernel"
	liteStrip "$3/boot/kernel/kernel"
	cp -R "$1/boot/lua" "$1/boot/defaults" "$3/boot/"
	install -m 0644 "$repo/files/lite/loader.conf" "$3/boot/loader.conf"
	install -m 0644 "$repo/files/lite/lite.conf" "$3/rpi-lite/lite.conf"
	if [ "${liteRootPack:-gzip}" = none ]; then
		cp "$2.ufs" "$3/boot/mfsroot"
	else
		gzip -9 -c "$2.ufs" > "$3/boot/mfsroot.gz"
	fi
}

# liteFirmwareTrim BOOT: remove the firmware variants of liteFirmwareSkip
# from the FAT partition BOOT; stops when config.txt asks for one of them.
liteFirmwareTrim() {
	if grep -Eq '^[[:space:]]*(start_x|start_debug|start_file|fixup_file|camera_auto_detect)=|^[[:space:]]*gpu_mem=16$' "$1/config.txt"; then
		die "config.txt selects a firmware variant: clear liteFirmwareSkip or change config.txt"
	fi
	for tName in $liteFirmwareSkip; do
		rm -f "$1/$tName"
	done
}

# liteFatMb BOOT: size of the FAT file system in MB: the files plus 15% and
# 4 MB of room for the settings, at least 33 (the smallest FAT16 makefs makes).
liteFatMb() {
	fatKb=$(du -sk "$1" | cut -f 1)
	fatMb=$(((fatKb * 115 / 100 + 1023) / 1024 + 4))
	[ "$fatMb" -ge 33 ] || fatMb=33
	echo "$fatMb"
}

# liteMakeRoot ROOT: the memory root as UFS in ROOT.ufs (few free blocks, it lives in RAM).
liteMakeRoot() {
	makefs -t ffs -B little -o version=2 -b "$liteRootFree" -f 200 "$1.ufs" "$1"
}

# liteMakeImage BOOT FAT IMG: makefs msdos (label EFI) and mkimg; FAT only,
# first and active, as the full image's boot partition.
liteMakeImage() {
	makefs -t msdos -o fat_type=16 -o volume_label=EFI -s "$(liteFatMb "$1")m" "$2" "$1"
	mkimg -s mbr -H 255 -T 63 -a 1 -p fat32lba:="$2" -o "$3"
}

# liteSize PATH...: "size name" lines, human readable, for the report.
liteSize() {
	for sPath in "$@"; do
		[ -e "$sPath" ] && printf '  %8s  %s\n' "$(du -hd 0 "$sPath" | cut -f 1)" "$sPath"
	done
	return 0
}

# liteReport ROOT BOOT DONOR: the sizes a first run needs to turn [U] into [M].
liteReport() {
	say "sizes (kernel, rescue, libraries, modules, memory root)"
	liteSize "$2/boot/kernel/kernel" "$1/rescue/rescue" "$1/lib" "$1/usr" "$1/boot/kernel" \
	    "$1/boot/modules" "$1/boot/firmware" "$2/boot/mfsroot.gz" "$2/boot/mfsroot" "$2" "$1.ufs"
	say "kernel modules available in the scratch root, by size"
	find "$3/boot/kernel" -name "*.ko" -exec ls -S {} + 2> /dev/null | head -20 || true
}
