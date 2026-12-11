#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The ports reference list (ports.conf) and the overlay.  Sourced, never run.
# Uses ports, driverOwner (ports.conf, components.conf).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# portRows ARCH: the entries of the list, one per line, of ARCH ("" = all).
portRows() {
	echo "$ports" | while read -r prRepo prCommit prPath prCat prArch prSum; do
		[ -n "$prRepo" ] || continue
		[ -z "${1:-}" ] || [ "$prArch" = "$1" ] || continue
		echo "$prRepo $prCommit $prPath $prCat $prArch $prSum"
	done
}

# portSource REPOSITORY COMMIT SUM CACHEDIR: download the archive of COMMIT
# (checked by SUM, "-" = unpinned) and unpack it once into CACHEDIR; prints
# the directory of the unpacked tree.
portSource() {
	psTar=$4/$1-$2.tar.gz
	psDir=$4/$1-$2
	fetchSource "https://codeload.github.com/$driverOwner/$1/tar.gz/$2" "$psTar" "$3"
	if [ ! -d "$psDir" ]; then
		mkdir -p "$psDir.part"
		tar -xzf "$psTar" -C "$psDir.part" --strip-components 1
		mv "$psDir.part" "$psDir"
	fi
	echo "$psDir"
}

# portPlace SRCTREE PATH CATEGORY DEST: copy the port directory PATH of
# SRCTREE to DEST/CATEGORY/<name of PATH>; stops when it is missing.
portPlace() {
	[ -f "$1/$2/Makefile" ] || die "no port at $2 in the archive of $1"
	ppDest=$4/$3/$(basename "$2")
	rm -rf "$ppDest"
	mkdir -p "$4/$3"
	cp -R "$1/$2" "$ppDest"
}

# portVar PORTDIR NAME: the value of NAME = ... in the port's Makefile.
portVar() {
	sed -n "s/^$2=[[:space:]]*\\([^[:space:]]*\\).*/\\1/p" "$1/Makefile" | head -n 1
}
