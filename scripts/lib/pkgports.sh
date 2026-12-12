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

# ghDistfile ACCOUNT PROJECT DISTVERSIONFULL TAG: the distfile name USE_GITHUB
# gives (Mk/bsd.sites.mk of the ports tree): ACCOUNT-PROJECT-TAG_GH0.tar.gz when
# TAG equals DISTVERSIONFULL, else ACCOUNT-PROJECT-DISTVERSIONFULL-TAG_GH0.tar.gz
# (a tag v1.2.0 with DISTVERSION 1.2.0, or a commit id). Slashes become dashes.
ghDistfile() {
	gdTag=$(echo "$4" | tr / -)
	if [ "$4" = "$3" ]; then
		echo "$1-$2-${gdTag}_GH0.tar.gz"
	else
		echo "$1-$2-$3-${gdTag}_GH0.tar.gz"
	fi
}

# portDistfile PORTDIR: ghDistfile for the port's Makefile (GH_ACCOUNT, default
# spagu; GH_PROJECT; DISTVERSIONPREFIX, DISTVERSION, DISTVERSIONSUFFIX; GH_TAGNAME,
# default DISTVERSIONFULL as in the framework).
portDistfile() {
	pdAccount=$(portVar "$1" GH_ACCOUNT)
	pdFull=$(portVar "$1" DISTVERSIONPREFIX)$(portVar "$1" DISTVERSION)$(portVar "$1" DISTVERSIONSUFFIX)
	pdTag=$(portVar "$1" GH_TAGNAME)
	ghDistfile "${pdAccount:-spagu}" "$(portVar "$1" GH_PROJECT)" "$pdFull" "${pdTag:-$pdFull}"
}

# portVar PORTDIR NAME: the value of NAME = ... in the port's Makefile.
portVar() {
	sed -n "s/^$2=[[:space:]]*\\([^[:space:]]*\\).*/\\1/p" "$1/Makefile" | head -n 1
}
