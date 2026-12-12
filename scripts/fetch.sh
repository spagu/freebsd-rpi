#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Download every input of the image for one FreeBSD release into the cache:
# base system packages (pkgbase), boot files (rpi-firmware, u-boot) and the
# Pi 5 UEFI firmware.  Packages are checked by pkg against the FreeBSD
# signing keys, the UEFI archive against the SHA-256 in components.conf.
#
#   scripts/fetch.sh RELEASE        e.g. scripts/fetch.sh 15.1
#
# Environment: CACHE (default ./cache); PKG_ARCH=armv7 fetches the inputs of
# the 32-bit image into cache/armv7-RELEASE (no UEFI firmware).  Runs on FreeBSD (pkg, fetch, tar),
# any architecture; no root needed.  A second run downloads only what changed.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
releaseSet "$1" || exit 1
need pkg fetch tar
dir=${CACHE:-./cache}/$relTag
[ "$relArch" != armv7 ] || bootPackages=$bootPackagesArmv7
[ -d "/usr/share/keys/$relBaseKeys" ] ||
    die "no pkgbase keys for FreeBSD $relMajor on this host: /usr/share/keys/$relBaseKeys"

say "pkg repositories for $relAbi"
writeRepos "$dir/repos"
mkdir -p "$dir/db"
pkgFor "$dir" -o PKG_DBDIR="$dir/db" update -f

say "base packages: $basePackages"
# shellcheck disable=SC2086 # one word per package
pkgFor "$dir" -o PKG_DBDIR="$dir/db" fetch -d -r FreeBSD-base $basePackages

say "boot packages: $bootPackages"
rm -rf "${dir:?}/fetched" "${dir:?}/boot"
# shellcheck disable=SC2086 # one word per package
pkgFor "$dir" -o PKG_DBDIR="$dir/db" fetch -o "$dir/fetched" -r FreeBSD-ports $bootPackages
mkdir -p "$dir/boot"
find "$dir/fetched" -name '*.pkg' | while read -r p; do
	tar -xf "$p" -C "$dir/boot" --exclude '+*'
done

if [ "$relArch" != armv7 ]; then
	say "Pi 5 UEFI firmware $uefiVersion"
	fetchChecked "$uefiUrl" "$dir/uefi/$(basename "$uefiUrl")" "$uefiSha256"
	rm -rf "${dir:?}/uefi/files"
	mkdir -p "$dir/uefi/files"
	tar -xf "$dir/uefi/$(basename "$uefiUrl")" -C "$dir/uefi/files"
fi

say "done: $dir"
