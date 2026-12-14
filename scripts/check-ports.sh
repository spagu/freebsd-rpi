#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Check an assembled overlay against components.conf: every driver of
# driverDirs has a port that builds its folder of driversRepo
# (GH_PROJECT, WRKSRC_SUBDIR) at driversRef (GH_TAGNAME: a tag as it is, or
# a commit id), distinfo lists the archive the port fetches, and no module of
# driverSkip is in the plist.  Prints one line per problem; non-zero status if any.
#
#   scripts/check-ports.sh OVERLAY
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/pkgports.sh"
# shellcheck source=components.conf
. "$here/components.conf"
# shellcheck source=ports.conf
. "$here/ports.conf"

[ $# -eq 1 ] || die "usage: $0 OVERLAY"
overlay=$1
problems=$(mktemp)
trap 'rm -f "$problems"' EXIT
# problem TEXT: report it (the loops below run in subshells, so a file).
problem() { echo "check-ports: $*" | tee -a "$problems" >&2; }

# checkPort DRIVER PORTDIR: the rules for one port.
checkPort() {
	cpProject=$(portVar "$2" GH_PROJECT)
	[ "$cpProject" = "$driversRepo" ] || problem "$1: GH_PROJECT is '$cpProject', components.conf says '$driversRepo'"
	cpTag=$(portVar "$2" GH_TAGNAME)
	[ "$cpTag" = "$driversRef" ] || problem "$1: GH_TAGNAME is '$cpTag', components.conf says '$driversRef'"
	cpSub=$(portVar "$2" WRKSRC_SUBDIR)
	[ "$cpSub" = "drivers/$1" ] || problem "$1: WRKSRC_SUBDIR is '$cpSub', expected 'drivers/$1'"
	cpFile=$(portDistfile "$2")
	for cpKey in SHA256 SIZE; do
		grep -qF "$cpKey ($cpFile) = " "$2/distinfo" 2> /dev/null ||
		    problem "$1: distinfo has no $cpKey of $cpFile"
	done
	for cpSkip in $driverSkip; do
		! grep -q "/$cpSkip.ko" "$2/pkg-plist" 2> /dev/null || problem "$1: plist has skipped module $cpSkip"
	done
}

echo "$driverDirs" | while read -r crDriver _; do
	[ -n "$crDriver" ] || continue
	crOrigin=$(portRows "" | awk -v r="$crDriver" '$2 == r { print $1; exit }')
	crDir=$overlay/$crOrigin
	if [ -z "$crOrigin" ] || [ ! -f "$crDir/Makefile" ]; then
		problem "$crDriver: no port in the overlay"
		continue
	fi
	checkPort "$crDriver" "$crDir"
done
[ ! -s "$problems" ]
