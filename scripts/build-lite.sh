#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Assemble the lite or the micro image of one FreeBSD release from the cache:
#   out/freebsd-rpi-lite-RELEASE-N.img (micro: freebsd-rpi-micro-...), .img.xz (COMPRESS=none: without) and
#   their .sha256 files
# One FAT partition holds firmware, u-boot, RPI_EFI.fd, the loader, the
# kernel, config.txt and a gzip-compressed UFS root the loader loads into
# memory (mfsroot).  The root is /rescue plus a few programs and our drivers.
# No pkg on the board; see docs/BUILD.md, "Lite image".  The micro variant
# has no /rescue and no ntpd (microPackages, microBins) and keeps the root
# uncompressed on the FAT partition: the smallest download.
#
#   scripts/build-lite.sh RELEASE [N] [lite|micro]    N: build number (default 1)
#
# Environment: CACHE (default ./cache), WORK (./work), OUT (./out), COMPRESS.
# Runs on FreeBSD as root; run fetch.sh and build-modules.sh for RELEASE first.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/stage.sh"
. "$here/lib/licences.sh"
. "$here/lib/slim.sh"
. "$here/lib/litestage.sh"
. "$here/lib/litefat.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -ge 1 ] && [ $# -le 3 ] || die "usage: $0 RELEASE [N] [lite|micro] (RELEASE one of: $supportedReleases)"
releaseSet "$1" || exit 1
build=${2:-1}
variant=${3:-lite}
liteRootPack=gzip
case $variant in
lite) ;;
micro)
	litePackages=$microPackages
	liteExtraBins=$microBins
	liteRootPack=none
	;;
*) die "unknown variant: $variant (lite or micro)" ;;
esac
need pkg makefs mkimg kldxref xz sha256 gzip strip ldd
[ "$(id -u)" = 0 ] || die "run as root: the root file system keeps owners and modes"
dir=${CACHE:-./cache}/$1
work=${WORK:-./work}/$variant-$1
out=${OUT:-./out}
name=freebsd-rpi-$variant-$1-$build
[ -d "$dir/boot" ] || die "no boot files for $1: run scripts/fetch.sh $1"
[ -d "$dir/modules" ] || die "no modules for $1: run scripts/build-modules.sh $1"

checkLicences
removeTree "${work:?}"
mkdir -p "$work" "$out"

say "scratch root with the base packages"
liteDonor "$work/donor"
say "memory root"
[ "$variant" != lite ] || liteRescue "$work/donor" "$work/root"
liteExtras "$work/donor" "$work/root"
liteKernelMods "$work/donor" "$work/root"
liteDrivers "$work/root"
liteEtc "$work/root"
say "FAT partition"
stageBoot "$work/donor" "$work/efi"
liteFirmwareTrim "$work/efi"
liteMakeRoot "$work/root"
liteBoot "$work/donor" "$work/root" "$work/efi"
say "licence check of the staged files"
checkStaged "$work"
liteReport "$work/root" "$work/efi" "$work/donor"

say "image $name.img"
liteMakeImage "$work/efi" "$work/efi.fat" "$out/$name.img"
imageFinish "$out" "$name"
say "size: $(du -h "$out/$name.img" | cut -f 1), $(cat "$out/$name.img.sha256")"
[ ! -f "$out/$name.img.xz" ] || say "download: $(du -h "$out/$name.img.xz" | cut -f 1), $(cat "$out/$name.img.xz.sha256")"
