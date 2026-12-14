#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Assemble the SD card image of one FreeBSD release from the cache:
#   out/freebsd-rpi-RELEASE-N.img, .img.xz (COMPRESS=none: without) and
#   their .sha256 files
# Layout as the stock RPI image: MBR, FAT partition first (active), then a
# FreeBSD slice with one UFS partition labelled rootfs, grown at first boot.
#
#   scripts/build-image.sh RELEASE [N]      N: build number (default 1)
#
# Environment: CACHE (default ./cache), WORK (./work), OUT (./out),
# USB_DEVICE (off, serial, net, serialnet: Zero 2 W USB device mode, see
# scripts/lib/usbdevice.sh; default off), PKG_ARCH=armv7 (the 32-bit image
# for the Pi 2 Model B v1.1, out/freebsd-rpi-armv7-RELEASE-N.img: no driver
# modules, so no build-modules.sh run).
# Runs on FreeBSD as root, any architecture (makefs and mkimg are not tied
# to one); run fetch.sh and build-modules.sh for RELEASE first.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/stage.sh"
. "$here/lib/licences.sh"
. "$here/lib/pkgimage.sh"
. "$here/lib/usbdevice.sh"
. "$here/lib/slim.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: $0 RELEASE [N] (RELEASE one of: $supportedReleases)"
releaseSet "$1" || exit 1
build=${2:-1}
need pkg makefs mkimg kldxref pw xz sha256
[ "$(id -u)" = 0 ] || die "run as root: the root file system keeps owners and modes"
dir=${CACHE:-./cache}/$relTag
work=${WORK:-./work}/$relTag
out=${OUT:-./out}
name=freebsd-rpi-$relTag-$build
[ -d "$dir/boot" ] || die "no boot files for $relTag: run scripts/fetch.sh $1"
[ "$relArch" = armv7 ] || [ -d "$dir/modules" ] || die "no modules for $1: run scripts/build-modules.sh $1"

checkLicences
removeTree "${work:?}"
mkdir -p "$work" "$out"

say "root file system"
stageRoot "$work/root"
say "FAT partition"
stageBoot "$work/root" "$work/efi"
stageKeysTemplate "$work/efi"
[ "$relArch" = armv7 ] || usbDeviceStage "$work/root" "$work/efi" "${USB_DEVICE:-off}"
say "licence check of the staged files"
checkStaged "$work"
stageTrim "$work/root"

say "file system images"
makefs -t ffs -B little -o label=rootfs -o version=2 -o softupdates=1 \
    -b "$(rootFree)" -f "$(rootFree)" "$work/root.ufs" "$work/root"
makefs -t msdos -o fat_type=16 -o volume_label=EFI -s 50m "$work/efi.fat" "$work/efi"

say "image $name.img"
mkimg -s bsd -p freebsd-ufs:="$work/root.ufs" -o "$work/slice.img"
mkimg -s mbr -H 255 -T 63 -a 1 -p fat32lba:="$work/efi.fat" \
    -p freebsd:="$work/slice.img" -o "$out/$name.img"
imageFinish "$out" "$name"
say "size: $(du -h "$out/$name.img" | cut -f 1), $(cat "$out/$name.img.sha256")"
[ ! -f "$out/$name.img.xz" ] || say "download: $(du -h "$out/$name.img.xz" | cut -f 1), $(cat "$out/$name.img.xz.sha256")"
