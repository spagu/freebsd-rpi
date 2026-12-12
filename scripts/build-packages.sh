#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Build the driver packages from the ports overlay: assemble the ports of
# scripts/ports.conf, build each one for this machine's architecture with the
# FreeBSD ports framework against a ports tree at the quarterly branch.
#   out/packages/RELEASE/freebsd-rpi-wifi-kmod-0.22.20.pkg ...
# aarch64: the Raspberry Pi ports; amd64: the laptop ports.  Package names
# stay freebsd-rpi-<name>-kmod, so freebsd-rpi-update keeps working.
#
#   scripts/build-packages.sh RELEASE
#
# Environment: CACHE (./cache), WORK (./work), OUT (./out), PKG_ARCH (default
# uname -p), PORTS_DIR (an existing ports tree instead of the clone).
# Output also: OUT/ports, the overlay as built.  Runs on FreeBSD (root).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/kernsrc.sh"
. "$here/lib/pkgports.sh"
# shellcheck source=components.conf
. "$here/components.conf"
# shellcheck source=ports.conf
. "$here/ports.conf"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
PKG_ARCH=${PKG_ARCH:-$(uname -p)}
export PKG_ARCH
releaseSet "$1" || exit 1
need pkg git make tar
dir=${CACHE:-./cache}/$1
work=${WORK:-./work}/pkg-$1
out=${OUT:-./out}/packages/$1
overlay=$work/overlay
rm -rf "${work:?}" "$out"
# bsd.port.mk copies a package to PKGREPOSITORY only when PACKAGES exists.
mkdir -p "$work/packages" "$out" "$dir"

# The ports tree of the release's quarterly branch, cloned once into the cache.
portsTree=${PORTS_DIR:-$dir/ports-$portsBranch}
if [ ! -f "$portsTree/Mk/bsd.port.mk" ]; then
	say "ports tree $portsBranch"
	git clone -q --depth 1 -b "$portsBranch" "$portsGitUrl" "$portsTree" || die "cannot clone $portsGitUrl at $portsBranch"
fi

say "kernel sources: FreeBSD-src-sys $1"
kernelSources "$dir"

sh "$here/assemble-ports.sh" "$overlay"
sh "$here/check-ports.sh" "$overlay" || die "the overlay does not match components.conf"

# The overlay's ports are found by origin through OVERLAYS (dependencies too).
OVERLAYS=$overlay
export OVERLAYS
portRows "$PKG_ARCH" | while read -r bpRepo _ bpPath bpCat _; do
	bpDir=$overlay/$bpCat/$(basename "$bpPath")
	say "package $bpCat/$(basename "$bpPath") ($bpRepo)"
	make -C "$bpDir" PORTSDIR="$portsTree" SRC_BASE="$ksBase" BATCH=yes \
	    DISTDIR="$dir/distfiles" WRKDIRPREFIX="$work/wrk" PACKAGES="$work/packages" PKGREPOSITORY="$out" package ||
	    die "building $bpCat/$(basename "$bpPath") failed"
done
ls "$out"/*.pkg > /dev/null 2>&1 || die "no package built for $PKG_ARCH"
# The overlay as built, for publish-repo.sh (the published ports tree).
rm -rf "${OUT:-./out}/ports"
cp -R "$overlay" "${OUT:-./out}/ports"
