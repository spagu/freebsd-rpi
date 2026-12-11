#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Turn the packages of build-packages.sh into a signed pkg repository for the
# ABI of this machine: a plain static tree any HTTP server (or a directory,
# file:// URL) can serve:
#   SITE/FreeBSD:15:aarch64/kmods_1/{meta.conf,packagesite.pkg,data.pkg,All/*.pkg}
# and pack it, with the ports overlay, as OUT/pkg-repo-<arch>.tar.gz.  The
# archives of the machines (aarch64, amd64) are merged and published by
# scripts/publish-release.sh.
#
#   scripts/publish-repo.sh RELEASE
#
# Environment: SIGNING_KEY (private key file, required), OUT (./out),
# SITE (default $OUT/site), PKG_ARCH (default uname -p).  Runs on FreeBSD.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
PKG_ARCH=${PKG_ARCH:-$(uname -p)}
export PKG_ARCH
releaseSet "$1" || exit 1
need pkg tar
key=${SIGNING_KEY:-}
[ -n "$key" ] && [ -s "$key" ] || die "set SIGNING_KEY to the private key file (scripts/make-signing-key.sh)"
out=${OUT:-./out}
site=${SITE:-$out/site}
tree=$site/$relAbi/$relKmods
ls "$out/packages/$1"/*.pkg > /dev/null 2>&1 || die "no packages for $1: run scripts/build-packages.sh $1"
[ -d "$out/ports" ] || die "no $out/ports: run scripts/build-packages.sh $1"

mkdir -p "$tree/All"
cp "$out/packages/$1"/*.pkg "$tree/All/"
say "pkg repo $tree"
pkg repo "$tree" "$key"
asset=$out/pkg-repo-$relArch.tar.gz
tar -czf "$asset" -C "$site" "$relAbi" -C "$out" ports
say "archive $asset"
