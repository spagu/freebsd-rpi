#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Publish by hand: merge the per-machine archives of publish-repo.sh
# (out/pkg-repo-aarch64.tar.gz, out/pkg-repo-amd64.tar.gz; whichever exist)
# into one tree with the ports overlay, its tar.gz and SHA-256 and the index
# page, pack it as out/pkg-repo.tar.gz, attach it to the release TAG of the
# site repository and start its deploy workflow, which unpacks the newest
# pkg-* release at https://freebsd.tradik.com/m/ports/.
#
#   scripts/publish-release.sh pkg-20261211
#   scripts/publish-release.sh -n pkg-20261211    only build out/pkg-repo.tar.gz
#
# Environment: OUT (./out), SITE_REPO (spagu/freebsd-raspberry).  Needs tar
# and gh (logged in); runs on any host.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/pkgsite.sh"

dry=0
if [ "${1:-}" = -n ]; then dry=1; shift; fi
[ $# -eq 1 ] || die "usage: $0 [-n] TAG (pkg-<date>)"
case $1 in pkg-?*) ;; *) die "tag must be pkg-*: $1" ;; esac
tag=$1
out=${OUT:-./out}
siteRepo=${SITE_REPO:-spagu/freebsd-raspberry}
need tar
[ "$dry" = 1 ] || need gh
ls "$out"/pkg-repo-*.tar.gz > /dev/null 2>&1 || die "no $out/pkg-repo-<arch>.tar.gz: run make repo on each machine"

site=$out/site-merged
rm -rf "$site"
mkdir -p "$site"
for archive in "$out"/pkg-repo-*.tar.gz; do
	say "merge $archive"
	tar -xzf "$archive" -C "$site"
done
packPorts "$site"
writeIndex "$site"
tar -czf "$out/pkg-repo.tar.gz" -C "$site" .
say "archive $out/pkg-repo.tar.gz"
[ "$dry" = 0 ] || exit 0

if gh release view "$tag" -R "$siteRepo" > /dev/null 2>&1; then
	gh release upload "$tag" "$out/pkg-repo.tar.gz" -R "$siteRepo" --clobber
else
	gh release create "$tag" "$out/pkg-repo.tar.gz" -R "$siteRepo" \
	    --title "Driver packages $tag" --notes "Static pkg repository tree and ports overlay, built from spagu/freebsd-rpi-images."
fi
gh workflow run deploy.yml -R "$siteRepo" --ref main
