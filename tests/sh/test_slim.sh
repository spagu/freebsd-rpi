#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/slim.sh: root trim, free space, checksums and compression,
# with stub sha256 and xz.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=slim
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/slim.sh"
BIN=$WORK/bin
PATH=$BIN:$PATH
stub "$BIN" sha256 'echo "sum $2"'
stub "$BIN" xz 'echo "xz $*" >> "$LOG"; for a; do f=$a; done; echo packed > "$f.xz"'
LOG=$WORK/log
export LOG

# stageTrim: catalogue and cache go, installed-package database stays.
root=$WORK/root
mkdir -p "$root/var/db/pkg/repos/FreeBSD-base" "$root/var/cache/pkg"
echo db > "$root/var/db/pkg/local.sqlite"
echo cat > "$root/var/db/pkg/repos/FreeBSD-base/db"
echo pkg > "$root/var/cache/pkg/FreeBSD-runtime.pkg"
stageTrim "$root"
[ ! -e "$root/var/db/pkg/repos" ] && check ok "repository catalogue removed" || check fail "catalogue left"
expectFile "installed-package database kept" "$root/var/db/pkg/local.sqlite"
expectEq "package cache empty but present" "" "$(ls "$root/var/cache/pkg")"
(stageTrim "$WORK/none") && check ok "trim of a bare root" || check fail "stageTrim on a missing root"

# rootFree: 5% unless ROOT_FREE says otherwise.
expectEq "default free space" "5%" "$(rootFree)"
expectEq "ROOT_FREE" "1%" "$(ROOT_FREE=1% rootFree)"

# imageFinish: checksum, then xz with its checksum.
out=$WORK/out
mkdir -p "$out"
echo img > "$out/i.img"
imageFinish "$out" i
expectEq "image checksum" "sum i.img" "$(cat "$out/i.img.sha256")"
expectIn "xz on all cores, original kept" "$LOG" "xz -T 0 --memlimit-compress=50% -9 -k -f $out/i.img"
expectEq "compressed checksum" "sum i.img.xz" "$(cat "$out/i.img.xz.sha256")"
rm -f "$out"/i.img.*
: > "$LOG"
COMPRESS=none imageFinish "$out" i
expectFile "COMPRESS=none still sums" "$out/i.img.sha256"
[ ! -e "$out/i.img.xz" ] && [ ! -s "$LOG" ] && check ok "COMPRESS=none skips xz" || check fail "xz ran with COMPRESS=none"
st=0
msg=$( (COMPRESS=zstd imageFinish "$out" i) 2>&1) || st=$?
expectEq "unknown COMPRESS stops" "1 error: COMPRESS must be xz or none, not: zstd" "$st $msg"
finish
