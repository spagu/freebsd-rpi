#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Runs as root inside the FreeBSD VM: the build steps with the cache kept in
# /root/cache (it survives between runs, on the VM disk).
#
#   guest.sh RELEASE N [lite|micro|packages]
#       lite, micro: that image instead of the full one; packages: the driver
#       packages from the ports overlay and the signed repository (key in
#       /root/pkg-signing.key, put there by vmctl.sh for this step only)
set -eu
[ $# -ge 2 ] && [ $# -le 3 ] || { echo "usage: $0 RELEASE N [lite|micro|packages]" >&2; exit 1; }
kind=${3:-full}
case $kind in full | lite | micro | packages) ;; *) echo "usage: $0 RELEASE N [lite|micro|packages]" >&2; exit 1 ;; esac
cd "$(dirname "$0")/../.."
export CACHE=/root/cache WORK=/root/work OUT=/root/out
if [ "$kind" = packages ]; then
	# The BASIC-CLOUDINIT image has no git; build-packages.sh clones the ports tree.
	command -v git > /dev/null || ASSUME_ALWAYS_YES=yes pkg install -y git
	make packages RELEASE="$1"
	SIGNING_KEY=/root/pkg-signing.key make repo RELEASE="$1"
	exit 0
fi
case $kind in full) target=image ;; *) target=image-$kind ;; esac
# Images of earlier builds would be copied to the host again with this one.
rm -f "$OUT"/freebsd-rpi-*.img*
# PKG_ARCH=armv7: the 32-bit full image, which has no driver modules.
arch=${PKG_ARCH:-aarch64}
[ "$arch" != armv7 ] || [ "$kind" = full ] || { echo "armv7: the full image only" >&2; exit 1; }
make fetch RELEASE="$1" ARCH="$arch"
[ "$arch" = armv7 ] || make modules RELEASE="$1"
make "$target" RELEASE="$1" BUILD="$2" ARCH="$arch"
