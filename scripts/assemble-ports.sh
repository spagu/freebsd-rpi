#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Assemble the ports overlay: fetch the port directory of every entry of
# scripts/ports.conf (archive of the listed commit, checked by its SHA-256)
# and place it at DEST/<category>/<port>/.
#
#   scripts/assemble-ports.sh DEST      the overlay tree
#   scripts/assemble-ports.sh -s        print the list with the SHA-256 of
#                                       each archive (to fill in ports.conf)
#
# Environment: CACHE (./cache); RELEASE_BUILD=1 stops on a "-" sum.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/pkgports.sh"
# shellcheck source=components.conf
. "$here/components.conf"
# shellcheck source=ports.conf
. "$here/ports.conf"

[ $# -ge 1 ] || die "usage: $0 DEST | -s"
src=${CACHE:-./cache}/ports-src

# printSums: the list with the real SHA-256 of every archive.
printSums() {
	portRows "" | while read -r psRepo psCommit psPath psCat psArch _; do
		portSource "$psRepo" "$psCommit" - "$src" > /dev/null
		echo "$psRepo $psCommit $psPath $psCat $psArch $(sha256Of "$src/$psRepo-$psCommit.tar.gz")"
	done
}

if [ "$1" = -s ]; then
	printSums
	exit 0
fi
mkdir -p "$1"
portRows "" | while read -r arRepo arCommit arPath arCat _ arSum; do
	say "port $arCat/$(basename "$arPath") from $arRepo $arCommit"
	arTree=$(portSource "$arRepo" "$arCommit" "$arSum" "$src")
	portPlace "$arTree" "$arPath" "$arCat" "$1"
done
