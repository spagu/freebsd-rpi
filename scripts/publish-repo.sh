#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Turn the packages of build-packages.sh into a signed pkg repository: a
# plain static tree any HTTP server (or a directory, file:// URL) can serve:
#   SITE/FreeBSD:15:aarch64/kmods_1/{meta.conf,packagesite.pkg,data.pkg,All/*.pkg}
#   SITE/index.html
#
#   scripts/publish-repo.sh RELEASE
#
# SITE is the tree relative to the repository URL (pkgRepoUrl without
# ${ABI}/kmods_N); it is also packed into OUT/pkg-repo.tar.gz, the release
# asset of packages.yml in spagu/freebsd-raspberry.
# Environment: SIGNING_KEY (private key file, required), OUT (./out),
# SITE (default $OUT/site).  New packages are added to the existing
# SITE tree, so older versions stay installable.  Runs on FreeBSD.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/release.sh"
. "$here/lib/pkgsite.sh"

[ $# -eq 1 ] || die "usage: $0 RELEASE (one of: $supportedReleases)"
releaseSet "$1" || exit 1
need pkg
key=${SIGNING_KEY:-}
[ -n "$key" ] && [ -s "$key" ] || die "set SIGNING_KEY to the private key file (scripts/make-signing-key.sh)"
out=${OUT:-./out}
site=${SITE:-$out/site}
tree=$site/$relAbi/$relKmods
ls "$out/packages/$1"/*.pkg > /dev/null 2>&1 || die "no packages for $1: run scripts/build-packages.sh $1"

mkdir -p "$tree/All"
cp "$out/packages/$1"/*.pkg "$tree/All/"
say "pkg repo $tree"
pkg repo "$tree" "$key"
writeIndex "$site" "$tree"
tar -czf "$out/pkg-repo.tar.gz" -C "$site" .
say "archive $out/pkg-repo.tar.gz"
