#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Check an assembled overlay against components.conf: every driver
# repository has a port (except portsPending), the port pins the ref of
# driverRepos (a tag as it is; a commit id for a repository without a tag),
# distinfo lists the archive the port fetches, and no module of driverSkip
# is in the plist.  Prints one line per problem; non-zero status if any.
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

# checkPort REPOSITORY REF PORTDIR: the rules for one port.
checkPort() {
	cpTag=$(portVar "$3" GH_TAGNAME)
	[ "$cpTag" = "$2" ] || problem "$1: GH_TAGNAME is '$cpTag', components.conf says '$2'"
	for cpKey in SHA256 SIZE; do
		grep -q "^$cpKey (spagu-$1-${cpTag}_GH0.tar.gz) = " "$3/distinfo" 2> /dev/null ||
		    problem "$1: distinfo has no $cpKey of spagu-$1-${cpTag}_GH0.tar.gz"
	done
	for cpSkip in $driverSkip; do
		! grep -q "/$cpSkip.ko" "$3/pkg-plist" 2> /dev/null || problem "$1: plist has skipped module $cpSkip"
	done
}

echo "$driverRepos" | while read -r crRepo crRef _; do
	[ -n "$crRepo" ] || continue
	case " $portsPending " in *" $crRepo "*) continue ;; esac
	crRow=$(portRows "" | awk -v r="$crRepo" '$1 == r { print $4 "/" $3; exit }')
	crDir=$overlay/${crRow%%/*}/$(basename "$crRow")
	if [ -z "$crRow" ] || [ ! -f "$crDir/Makefile" ]; then
		problem "$crRepo: no port in the overlay"
		continue
	fi
	checkPort "$crRepo" "$crRef" "$crDir"
done
[ ! -s "$problems" ]
