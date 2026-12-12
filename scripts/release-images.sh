#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Publish by hand: attach the compressed images of out/ (freebsd-rpi-*.img.xz,
# full and lite) and their .sha256 files to the GitHub release TAG of this
# repository.  Each image is checked against its .sha256 file first.  The
# release is created as a pre-release unless PRERELEASE=0; an existing
# release gets the files replaced.
#
#   scripts/release-images.sh v15.1-1
#   scripts/release-images.sh -n v15.1-1    only check and list the files
#
# Environment: OUT (./out), IMAGE_REPO (spagu/freebsd-rpi-images), PRERELEASE (1),
# RELEASE_NOTES (text put before the file list).  Needs gh (logged in); runs
# on any host.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"

dry=0
if [ "${1:-}" = -n ]; then dry=1; shift; fi
[ $# -eq 1 ] || die "usage: $0 [-n] TAG (v<release>-<build>)"
case $1 in v?*) ;; *) die "tag must be v*: $1" ;; esac
tag=$1
out=${OUT:-./out}
imageRepo=${IMAGE_REPO:-spagu/freebsd-rpi-images}
[ "$dry" = 1 ] || need gh
ls "$out"/freebsd-rpi-*.img.xz > /dev/null 2>&1 || die "no $out/freebsd-rpi-*.img.xz: run make vm-image or make vm-image-lite"

# The files to attach and the notes: every image with its checked SHA-256.
files=
notes=${RELEASE_NOTES:+$RELEASE_NOTES

}
for image in "$out"/freebsd-rpi-*.img.xz; do
	[ -f "$image.sha256" ] || die "no $image.sha256"
	sum=$(cut -d ' ' -f 1 "$image.sha256")
	[ "$(sha256Of "$image")" = "$sum" ] || die "checksum mismatch: $image"
	say "$(basename "$image") $sum"
	files="$files $image $image.sha256"
	notes="$notes\`$(basename "$image")\` SHA-256 \`$sum\`
"
done
[ "$dry" = 0 ] || exit 0

# shellcheck disable=SC2086 # one word per file; out/ paths of ours have no spaces
if gh release view "$tag" -R "$imageRepo" > /dev/null 2>&1; then
	gh release upload "$tag" $files -R "$imageRepo" --clobber
else
	preFlag=--prerelease
	[ "${PRERELEASE:-1}" != 0 ] || preFlag=
	gh release create "$tag" $files -R "$imageRepo" $preFlag --title "FreeBSD images $tag" --notes "$notes"
fi
