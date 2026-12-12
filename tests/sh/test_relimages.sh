#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/release-images.sh with a stub gh: no network.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=relimages
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
BIN=$WORK/bin
GHLOG=$WORK/gh.log
export GHLOG
stub "$BIN" gh 'echo "gh $*" >> "$GHLOG"; case $* in "release view"*) [ -z "${HAVE_RELEASE:-}" ] || exit 0; exit 1 ;; esac'
ri() { PATH=$BIN:$PATH OUT=$WORK/out "$@" sh "$REPO/scripts/release-images.sh" "$TAGARG"; }

o=$WORK/out
mkdir -p "$o"
for n in freebsd-rpi-15.1-1 freebsd-rpi-lite-15.1-1; do
	echo "$n" > "$o/$n.img.xz"
	echo "$(sha256Of "$o/$n.img.xz")  $n.img.xz" > "$o/$n.img.xz.sha256"
done
echo raw > "$o/freebsd-rpi-15.1-1.img"
full=$o/freebsd-rpi-15.1-1.img.xz
lite=$o/freebsd-rpi-lite-15.1-1.img.xz

TAGARG=v15.1-1
: > "$GHLOG"
ri env RELEASE_NOTES="not booted yet" > "$WORK/log" 2>&1 && check ok "release-images runs" || check fail "release-images"
expectIn "new release: pre-release with both images and sums" "$GHLOG" \
    "gh release create v15.1-1 $full $full.sha256 $lite $lite.sha256 -R spagu/freebsd-rpi-images --prerelease --title FreeBSD images v15.1-1"
expectIn "notes start with RELEASE_NOTES" "$GHLOG" "--notes not booted yet"
expectIn "notes list the SHA-256" "$GHLOG" "\`freebsd-rpi-lite-15.1-1.img.xz\` SHA-256 \`$(sha256Of "$lite")\`"
grep -q 'freebsd-rpi-15.1-1.img ' "$GHLOG" && check fail "raw image attached" || check ok "raw .img not attached"
: > "$GHLOG"
ri env PRERELEASE=0 > /dev/null 2>&1
grep -q -- --prerelease "$GHLOG" && check fail "PRERELEASE=0 ignored" || check ok "PRERELEASE=0: a full release"
: > "$GHLOG"
ri env HAVE_RELEASE=1 IMAGE_REPO=o/r > /dev/null 2>&1
expectIn "existing release: upload" "$GHLOG" "gh release upload v15.1-1 $full $full.sha256 $lite $lite.sha256 -R o/r --clobber"
: > "$GHLOG"
PATH=$BIN:$PATH OUT=$o sh "$REPO/scripts/release-images.sh" -n v1 > "$WORK/log" 2>&1
expectEq "-n calls no gh" 0 "$(wc -l < "$GHLOG" | tr -d ' ')"
expectIn "-n lists the files" "$WORK/log" "==> freebsd-rpi-lite-15.1-1.img.xz $(sha256Of "$lite")"

TAGARG=pkg-1
ri env > /dev/null 2>&1 && check fail "bad tag accepted" || check ok "tag must be v*"
sh "$REPO/scripts/release-images.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
TAGARG=v1
mkdir -p "$WORK/bare"
for c in sh ls dirname cat cut basename sha256 sha256sum shasum; do
	! command -v $c > /dev/null 2>&1 || ln -sf "$(command -v $c)" "$WORK/bare/$c"
done
PATH=$WORK/bare OUT=$o sh "$REPO/scripts/release-images.sh" v1 > /dev/null 2>&1 && check fail "no gh accepted" || check ok "gh is needed"
PATH=$BIN:$PATH OUT=$WORK/none sh "$REPO/scripts/release-images.sh" v1 > /dev/null 2>&1 && check fail "no images accepted" || check ok "no images stops"
echo changed >> "$lite"
: > "$GHLOG"
out=$(ri env 2>&1) && st=0 || st=$?
expectEq "changed image stops" "1 error: checksum mismatch: $lite" "$st $(echo "$out" | tail -1)"
expectEq "changed image: no gh" 0 "$(wc -l < "$GHLOG" | tr -d ' ')"
rm "$full.sha256"
ri env > /dev/null 2>&1 && check fail "missing sum accepted" || check ok "missing .sha256 stops"
finish
