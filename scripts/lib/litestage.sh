#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Staging of the lite image's memory root: /rescue, the few dynamic programs
# with their libraries, kernel modules, our modules and firmware, settings
# files.  Sourced by build-lite.sh, never run.  Uses dir, repo and the
# variables of components.conf.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# liteStrip FILE: strip an executable, library or module; a failure is only reported.
liteStrip() {
	strip "$1" 2> /dev/null || printf 'note: not stripped: %s\n' "$1" >&2
}

# liteDonor DONOR: scratch root with the packages of litePackages.
liteDonor() {
	pkgRootPrepare "$dir" "$1"
	# shellcheck disable=SC2086 # one word per package
	pkgFor "$dir" -r "$1" install -r FreeBSD-base $litePackages
}

# liteCopy DONOR ROOT PATH: PATH (relative) from DONOR into ROOT, same mode;
# links resolved.  A link already at the target is removed first: cp would
# write through it, and the links of liteRescue are absolute paths.
liteCopy() {
	mkdir -p "$2/$(dirname "$3")"
	rm -f "$2/$3"
	cp -L "$1/$3" "$2/$3"
}

# liteRescue DONOR ROOT: the crunched /rescue/rescue (stripped) once, and a
# symlink per command name in /rescue, /bin and /sbin (the binary picks its
# command from argv[0]); /sbin/init is the rescue init.  A file of /rescue
# that is not a hard link to the binary (the script dhclient-script) is
# copied as it is.
liteRescue() {
	[ -f "$1/rescue/rescue" ] || die "no /rescue/rescue in the scratch root: is FreeBSD-rescue in litePackages?"
	mkdir -p "$2/rescue" "$2/bin" "$2/sbin"
	cp "$1/rescue/rescue" "$2/rescue/rescue"
	liteStrip "$2/rescue/rescue"
	for rPath in "$1"/rescue/*; do
		rName=$(basename "$rPath")
		[ "$rName" = rescue ] && continue
		# shellcheck disable=SC3013 # -ef: sh of FreeBSD, dash and bash have it
		if [ "$rPath" -ef "$1/rescue/rescue" ]; then
			ln -sf rescue "$2/rescue/$rName"
		else
			cp "$rPath" "$2/rescue/$rName"
		fi
		ln -sf "/rescue/$rName" "$2/bin/$rName"
		ln -sf "/rescue/$rName" "$2/sbin/$rName"
	done
}

# liteLibs DONOR BIN: the shared libraries of BIN, one path per line.  ldd
# runs the dynamic linker of the build host (FreeBSD, same release).
liteLibs() {
	ldd -f '%p\n' "$1/$2" 2> /dev/null | grep '^/' || true
}

# liteExtras DONOR ROOT: each program of liteExtraBins that /rescue does not
# have, stripped, with its libraries (each once); then liteExtraFiles and
# the small termcap.
liteExtras() {
	for xBin in $liteExtraBins; do
		[ -e "$2/rescue/$(basename "$xBin")" ] && continue
		liteCopy "$1" "$2" "$xBin"
		liteStrip "$2/$xBin"
		for xLib in $(liteLibs "$1" "$xBin"); do
			[ -e "$2$xLib" ] && continue
			liteCopy "$1" "$2" "${xLib#/}"
			liteStrip "$2$xLib"
		done
	done
	for xFile in $liteExtraFiles; do
		[ -e "$1/$xFile" ] || { printf 'note: not in the scratch root: %s\n' "$xFile" >&2; continue; }
		liteCopy "$1" "$2" "$xFile"
	done
	# The small termcap of the base system (vt100, xterm) under the name
	# the shell's line editor reads; the full one is 200 KB.
	if [ -f "$1/etc/termcap.small" ]; then
		mkdir -p "$2/usr/share/misc"
		cp "$1/etc/termcap.small" "$2/usr/share/misc/termcap"
	fi
}

# liteKernelMods DONOR ROOT: the kernel modules of liteKernelModules into
# /boot/kernel of ROOT (stripped); a name without a file is only reported,
# because GENERIC may have it built in.  Then the hints.
liteKernelMods() {
	mkdir -p "$2/boot/kernel"
	for kName in $liteKernelModules; do
		if [ -f "$1/boot/kernel/$kName.ko" ]; then
			cp "$1/boot/kernel/$kName.ko" "$2/boot/kernel/$kName.ko"
			liteStrip "$2/boot/kernel/$kName.ko"
		else
			printf 'note: no module %s (built into GENERIC?)\n' "$kName" >&2
		fi
	done
	kldxref "$2/boot/kernel"
}

# liteDrivers ROOT: our modules, firmware and the module sets of the boards.
liteDrivers() {
	mkdir -p "$1/boot/modules" "$1/boot/firmware" "$1/usr/local/share/freebsd-rpi"
	install -m 0555 "$dir"/modules/*.ko "$1/boot/modules/"
	for dName in "$1"/boot/modules/*.ko; do liteStrip "$dName"; done
	install -m 0444 "$dir"/firmware/* "$1/boot/firmware/"
	install -m 0444 "$repo/files/rpi_boards.sh" "$1/usr/local/share/freebsd-rpi/boards.sh"
	install -m 0444 "$repo/files/rpi_wifi.sh" "$1/usr/local/share/freebsd-rpi/wifi.sh"
	kldxref "$1/boot/modules"
}

# liteEtc ROOT: rc, ttys with its gettytab and console shell, the dhclient hook, sshd and ntpd settings, mount points, hosts.
liteEtc() {
	mkdir -p "$1/etc/ssh" "$1/boot/efi" "$1/var" "$1/tmp" "$1/dev" "$1/root" "$1/usr/local/sbin"
	install -m 0555 "$repo/files/lite/rc" "$1/etc/rc"
	install -m 0444 "$repo/files/lite/ttys" "$1/etc/ttys"
	install -m 0444 "$repo/files/lite/gettytab" "$1/etc/gettytab"
	install -m 0555 "$repo/files/lite/console-login" "$1/etc/console-login"
	install -m 0444 "$repo/files/lite/dhclient-enter-hooks" "$1/etc/dhclient-enter-hooks"
	install -m 0444 "$repo/files/lite/ntp.conf" "$1/etc/ntp.conf"
	install -m 0444 "$repo/files/lite/sshd_config" "$1/etc/ssh/sshd_config"
	echo "127.0.0.1 localhost" > "$1/etc/hosts"
	# Empty: mount -u of rc reads it and reports a missing file.
	: > "$1/etc/fstab"
	chmod 1777 "$1/tmp"
}
