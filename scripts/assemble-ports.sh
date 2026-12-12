#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Assemble the ports overlay: fetch the commit of the ports repository that
# scripts/ports.conf names (one archive, checked by its SHA-256) and copy
# every listed port to DEST/<category>/<port>/.
#
#   scripts/assemble-ports.sh DEST      the overlay tree
#   scripts/assemble-ports.sh -s        print the portsSum line for ports.conf
#                                       (the SHA-256 of the archive)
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

if [ "$1" = -s ]; then
	portSource "$portsRepo" "$portsCommit" - "$src" > /dev/null
	echo "portsSum=$(sha256Of "$src/$portsRepo-$portsCommit.tar.gz")"
	exit 0
fi
mkdir -p "$1"
say "ports from $portsRepo $portsCommit"
tree=$(portSource "$portsRepo" "$portsCommit" "$portsSum" "$src")
portRows "" | while read -r arOrigin _; do
	portPlace "$tree" "$arOrigin" "$1"
done
