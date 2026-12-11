#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Names and versions of the driver packages.  Sourced, never run.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# pkgNameOf REPOSITORY: freebsd-rpi-wifi -> freebsd-rpi-wifi-kmod.
pkgNameOf() { echo "$1-kmod"; }

# commitOfArchive TARBALL: the commit id GitHub (git archive) stores in the
# pax header at the start of the .tar.gz, or nothing.
commitOfArchive() {
	gzip -dc "$1" 2> /dev/null | head -c 2048 | grep -a -o 'comment=[0-9a-f]\{40\}' |
	    head -n 1 | cut -d = -f 2
}

# pkgVersionOf REF TARBALL: a tag vX.Y.Z gives X.Y.Z; any other ref (main)
# gives 0.0.<yyyymmdd>.g<shortsha> (PKG_DATE overrides the date), which sorts
# below every tagged release, so a tag always supersedes a snapshot.
pkgVersionOf() {
	case $1 in
	v[0-9]*) echo "${1#v}" ;;
	*)
		pvSha=$(commitOfArchive "$2")
		[ -n "$pvSha" ] || { echo "error: no commit id in $2" >&2; return 1; }
		echo "0.0.${PKG_DATE:-$(date -u +%Y%m%d)}.g$(echo "$pvSha" | cut -c 1-7)"
		;;
	esac
}
