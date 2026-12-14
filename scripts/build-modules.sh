#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Build the driver modules of the drivers repository (components.conf) for one FreeBSD
# release and collect them, with their firmware, in the cache:
#   cache/RELEASE/modules/*.ko
#   cache/RELEASE/firmware/        Wi-Fi files under /boot/firmware names
#   cache/RELEASE/firmware-bt/     Bluetooth patch files
#   cache/RELEASE/tools-bt/        Bluetooth programs, rc script and manual pages
#                                  as the tree under /usr/local
# Kernel sources come from the FreeBSD-src-sys package of the same release,
# so a module always matches the kernel of the image.
#
#   scripts/build-modules.sh RELEASE
#
# Environment: CACHE (default ./cache); RELEASE_BUILD=1 stops on a driver
# drivers ref without a SHA-256 in components.conf (release images must be pinned).  Runs on FreeBSD arm64 (a Pi 5 or
# any aarch64 host); run scripts/fetch.sh RELEASE first.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/kernsrc.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
releaseSet "$1" || exit 1
need pkg fetch tar make cc
[ "$(uname -p)" = aarch64 ] || die "build modules on an aarch64 host (cross-building is not tested)"
dir=${CACHE:-./cache}/$1
[ -d "$dir/repos" ] || die "no cache for $1: run scripts/fetch.sh $1 first"
work=$dir/drivers

say "kernel sources: FreeBSD-src-sys $1"
kernelSources "$dir"
sysdir=$ksSysDir

rm -rf "$work" "$dir/modules" "$dir/firmware" "$dir/firmware-bt" "$dir/tools-bt"
mkdir -p "$work" "$dir/modules" "$dir/firmware" "$dir/firmware-bt" "$dir/tools-bt"

# The source archive of the drivers repository at driversRef (checked by
# driversSha256, "-" = unpinned), unpacked once.
say "$driversRepo at $driversRef"
fetchSource "https://github.com/$driverOwner/$driversRepo/archive/$driversRef.tar.gz" "$work/src.tar.gz" "$driversSha256"
mkdir -p "$work/src"
tar -xzf "$work/src.tar.gz" -C "$work/src" --strip-components 1

# buildDriver DIR TARGETS: run the make targets in drivers/DIR (the drivers
# reach common/ and VERSION of the archive by relative path).
buildDriver() {
	say "$1: make $2"
	for target in $(echo "$2" | tr ',' ' '); do
		make -C "$work/src/drivers/$1" SYSDIR="$sysdir" "$target" > "$work/$1.log" 2>&1 ||
		    die "$1: make $target failed, see $work/$1.log"
	done
	find "$work/src/drivers/$1" -name '*.ko' | while read -r ko; do
		name=$(basename "$ko" .ko)
		case " $driverSkip " in *" $name "*) continue ;; esac
		install -m 0555 "$ko" "$dir/modules/$name.ko"
	done
}

echo "$driverDirs" | while read -r driver targets; do
	[ -n "$driver" ] || continue
	case " $driverReposNot " in
	*" $1:$driver "*)
		say "$driver: left out for $1 (driverReposNot)"
		continue
		;;
	esac
	buildDriver "$driver" "$targets"
done

say "Wi-Fi firmware"
echo "$wifiFirmware" | while read -r board chip; do
	[ -n "$board" ] || continue
	sh "$work/src/drivers/wifi/tools/fetch-firmware.sh" -d "$dir/firmware" -b "$board" -c "$chip" > /dev/null ||
	    die "Wi-Fi firmware failed: $board $chip"
done

say "Bluetooth firmware"
(cd "$work/src/drivers/bluetooth" && sh tools/fetch-firmware.sh -i -d "$dir/firmware-bt" > /dev/null) ||
    die "Bluetooth firmware failed"

# The Bluetooth programs, the start script and the manual pages of what is
# built (the pages of the skipped modules are left out).
say "Bluetooth tools"
btSrc=$work/src/drivers/bluetooth
make -C "$btSrc/tools" DESTDIR="$dir/tools-bt" PREFIX=/usr/local install > "$work/bt-tools.log" 2>&1 ||
    die "Bluetooth tools install failed, see $work/bt-tools.log"
make -C "$btSrc" DESTDIR="$dir/tools-bt" PREFIX=/usr/local install-man > "$work/bt-man.log" 2>&1 ||
    die "Bluetooth manual pages failed, see $work/bt-man.log"
install -d "$dir/tools-bt/etc/rc.d"
install -m 0555 "$btSrc/rc.d/rpibt" "$dir/tools-bt/etc/rc.d/rpibt"
for skip in $driverSkip; do rm -f "$dir/tools-bt/share/man/man4/$skip.4.gz"; done
for tool in $btTools; do
	[ -x "$dir/tools-bt/sbin/$tool" ] || die "Bluetooth tools: $tool was not built"
done

say "modules: $(find "$dir/modules" -name '*.ko' -exec basename {} \; | sort | tr '\n' ' ')"
