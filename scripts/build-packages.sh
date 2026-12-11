#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Build one pkg package per driver repository from the modules of
# build-modules.sh:  out/packages/RELEASE/freebsd-rpi-wifi-kmod-0.22.20.pkg ...
# ABI FreeBSD:<major>:aarch64.  Run scripts/build-modules.sh RELEASE first.
#
#   scripts/build-packages.sh RELEASE
#
# Environment: CACHE (./cache), WORK (./work), OUT (./out), PKG_DATE
# (yyyymmdd of snapshot versions).  Runs on FreeBSD (needs pkg create).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/pkgversion.sh"
. "$here/lib/pkgmanifest.sh"
. "$here/lib/pkgstage.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
releaseSet "$1" || exit 1
need pkg install
dir=${CACHE:-./cache}/$1
work=${WORK:-./work}/pkg-$1
out=${OUT:-./out}/packages/$1
[ -f "$dir/modules.map" ] || die "no modules for $1: run scripts/build-modules.sh $1"
rm -rf "${work:?}" "$out"
mkdir -p "$work" "$out"

echo "$driverRepos" | while read -r pbRepo _; do
	[ -n "$pbRepo" ] || continue
	pbName=$(pkgNameOf "$pbRepo")
	pbVersion=$(awk -v r="$pbRepo" '$1 == r { print $2 }' "$dir/versions")
	[ -n "$pbVersion" ] || die "no version of $pbRepo in $dir/versions"
	stagePackage "$pbRepo" "$work/$pbName" "$work/$pbName.files" ||
	    die "$pbRepo built no module"
	pkgManifest "$pbName" "$pbVersion" "$(pkgLicenceField "$pbRepo" 2)" "$work/$pbName.files" \
	    > "$work/$pbName.ucl"
	say "$pbName $pbVersion"
	pkg create -M "$work/$pbName.ucl" -r "$work/$pbName" -o "$out"
done
