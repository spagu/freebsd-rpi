#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Build the driver modules of the freebsd-rpi-* repositories for one FreeBSD
# release and collect them, with their firmware, in the cache:
#   cache/RELEASE/modules/*.ko
#   cache/RELEASE/firmware/        Wi-Fi files under /boot/firmware names
#   cache/RELEASE/firmware-bt/     Bluetooth patch files
#   cache/RELEASE/modules.map      "repository module.ko" per line (packages)
#   cache/RELEASE/versions         "repository package-version" per line
# Kernel sources come from the FreeBSD-src-sys package of the same release,
# so a module always matches the kernel of the image.
#
#   scripts/build-modules.sh RELEASE
#
# Environment: CACHE (default ./cache); RELEASE_BUILD=1 stops on a driver
# ref without a SHA-256 in components.conf (release images must be pinned).  Runs on FreeBSD arm64 (a Pi 5 or
# any aarch64 host); run scripts/fetch.sh RELEASE first.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/pkgversion.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
releaseSet "$1" || exit 1
need pkg fetch tar make cc
[ "$(uname -p)" = aarch64 ] || die "build modules on an aarch64 host (cross-building is not tested)"
dir=${CACHE:-./cache}/$1
[ -d "$dir/repos" ] || die "no cache for $1: run scripts/fetch.sh $1 first"
src=$dir/src
work=$dir/drivers

say "kernel sources: FreeBSD-src-sys $1"
if [ ! -d "$src/usr/src/sys/kern" ]; then
	pkgRootPrepare "$dir" "$src"
	pkgFor "$dir" -r "$src" install -r FreeBSD-base FreeBSD-src-sys
fi
sysdir=$(cd "$src/usr/src/sys" && pwd)

rm -rf "$work" "$dir/modules" "$dir/firmware" "$dir/firmware-bt" "$dir/modules.map" "$dir/versions"
mkdir -p "$work" "$dir/modules" "$dir/firmware" "$dir/firmware-bt"

# buildRepo NAME REF SHA256 TARGETS: download the source at REF (checked by
# SHA256, "-" = unpinned), run the targets.
buildRepo() {
	say "$1 at $2: make $4"
	fetchSource "https://github.com/$driverOwner/$1/archive/$2.tar.gz" "$work/$1.tar.gz" "$3"
	echo "$1 $(pkgVersionOf "$2" "$work/$1.tar.gz")" >> "$dir/versions"
	mkdir -p "$work/$1"
	tar -xzf "$work/$1.tar.gz" -C "$work/$1" --strip-components 1
	for target in $(echo "$4" | tr ',' ' '); do
		make -C "$work/$1" SYSDIR="$sysdir" "$target" > "$work/$1.log" 2>&1 ||
		    die "$1: make $target failed, see $work/$1.log"
	done
	find "$work/$1" -name '*.ko' | while read -r ko; do
		name=$(basename "$ko" .ko)
		case " $driverSkip " in *" $name "*) continue ;; esac
		install -m 0555 "$ko" "$dir/modules/$name.ko"
		echo "$1 $name.ko" >> "$dir/modules.map"
	done
}

echo "$driverRepos" | while read -r repo ref sum targets; do
	[ -n "$repo" ] || continue
	buildRepo "$repo" "$ref" "$sum" "$targets"
done

say "Wi-Fi firmware"
echo "$wifiFirmware" | while read -r board chip; do
	[ -n "$board" ] || continue
	sh "$work/freebsd-rpi-wifi/tools/fetch-firmware.sh" -d "$dir/firmware" -b "$board" -c "$chip" > /dev/null ||
	    die "Wi-Fi firmware failed: $board $chip"
done

say "Bluetooth firmware"
(cd "$work/freebsd-rpi-bt" && sh tools/fetch-firmware.sh -i -d "$dir/firmware-bt" > /dev/null) ||
    die "Bluetooth firmware failed"

say "modules: $(find "$dir/modules" -name '*.ko' -exec basename {} \; | sort | tr '\n' ' ')"
