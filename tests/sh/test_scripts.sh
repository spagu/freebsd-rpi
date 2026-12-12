#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The entry scripts (fetch, build-modules, build-image) with stub commands,
# and files/config.txt.  No network, no root, no FreeBSD host needed.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=scripts
. "$(dirname "$0")/lib.sh"
mktmp
BIN=$WORK/bin
S=$REPO/scripts
export CACHE="$WORK/cache" WORK_LOG="$WORK/log"

# run SCRIPT ARGS...: output (stdout+stderr) and exit status in $out/$status.
run() { out=$(PATH=$BIN:$PATH sh "$@" 2>&1) && status=0 || status=$?; }

for s in fetch.sh build-modules.sh build-image.sh; do
	run "$S/$s"
	expectEq "$s without a release" 1 "$status"
	run "$S/$s" 14.3
	expectEq "$s refuses 14.3" "unsupported release: 14.3 (supported: 15.1 15.2 16.0)" "$out"
done

# fetch.sh: stub pkg serves a boot package, stub fetch the UEFI zip.
for c in pkg fetch; do stub "$BIN" "$c" "echo $c \"\$*\" >> \"\$WORK_LOG\"; exit 1"; done
run "$S/fetch.sh" 15.1
case $out in *"no pkgbase keys"*|*"download failed"*|*"error:"*) check ok "fetch.sh stops on a failing step" ;; *) check fail "fetch.sh: $out" ;; esac

mkdir -p "$WORK/pkgsrc/usr/local/share/rpi-firmware" "$WORK/serve" "$WORK/zip"
echo fw > "$WORK/pkgsrc/usr/local/share/rpi-firmware/start4.elf"
echo meta > "$WORK/pkgsrc/+MANIFEST"
tar -cf "$WORK/fw.pkg" -C "$WORK/pkgsrc" .
echo efi > "$WORK/zip/RPI_EFI.fd"
tar -cf "$WORK/serve/uefi.zip" -C "$WORK/zip" RPI_EFI.fd
export FWPKG="$WORK/fw.pkg" SERVE="$WORK/serve"
stub "$BIN" pkg 'echo pkg "$*" >> "$WORK_LOG"; while [ $# -gt 0 ]; do [ "$1" = -o ] && [ -n "${2##*=*}" ] && { mkdir -p "$2/All"; cp "$FWPKG" "$2/All/fw.pkg"; }; shift; done'
stub "$BIN" fetch 'cp "$SERVE/uefi.zip" "$3"'
sum=$(sha256sum "$WORK/serve/uefi.zip" | cut -d ' ' -f 1)
sed "s/^uefiSha256=.*/uefiSha256=$sum/" "$REPO/scripts/components.conf" > "$WORK/components.conf"
mkdir -p "$WORK/s/lib"
cp "$S"/*.sh "$WORK/s/"
cp "$S"/lib/*.sh "$WORK/s/lib/"
cp "$WORK/components.conf" "$WORK/s/components.conf"
if [ -d /usr/share/keys/pkgbase-15 ]; then
	run "$WORK/s/fetch.sh" 15.1
	expectEq "fetch.sh runs" 0 "$status"
	expectFile "boot package extracted" "$CACHE/15.1/boot/usr/local/share/rpi-firmware/start4.elf"
	[ ! -e "$CACHE/15.1/boot/+MANIFEST" ] && check ok "package metadata not extracted" || check fail "+MANIFEST extracted"
	expectFile "UEFI extracted" "$CACHE/15.1/uefi/files/RPI_EFI.fd"
	expectIn "pkg update" "$WORK_LOG" "update -f"
else
	run "$WORK/s/fetch.sh" 15.1
	expectEq "fetch.sh needs the pkgbase keys" "error: no pkgbase keys for FreeBSD 15 on this host: /usr/share/keys/pkgbase-15" "$out"
fi

# build-modules.sh and build-image.sh guards.
stub "$BIN" uname 'echo amd64'
for c in make cc; do stub "$BIN" "$c" 'exit 0'; done
run "$S/build-modules.sh" 15.2
expectEq "build-modules.sh needs aarch64" "error: build modules on an aarch64 host (cross-building is not tested)" "$out"
stub "$BIN" uname 'echo aarch64'
run "$S/build-modules.sh" 16.0
expectEq "build-modules.sh needs the cache" "error: no cache for 16.0: run scripts/fetch.sh 16.0 first" "$out"
for c in makefs mkimg kldxref pw xz sha256; do stub "$BIN" "$c" 'exit 0'; done
stub "$BIN" id 'echo 1000'
run "$S/build-image.sh" 15.1 2 3
expectEq "build-image.sh takes at most two arguments" 1 "$status"
run "$S/build-image.sh" 15.1
expectEq "build-image.sh needs root" "error: run as root: the root file system keeps owners and modes" "$out"
stub "$BIN" id 'echo 0'
run "$S/build-image.sh" 16.0
expectEq "build-image.sh needs the boot files" "error: no boot files for 16.0: run scripts/fetch.sh 16.0" "$out"

# config.txt: one file, a section per board.
C=$REPO/files/config.txt
section() { awk -v s="[$1]" '/^\[/ { on = ($0 == s) } on' "$C"; }
for b in pi2 pi3 pi02 pi4; do
	section "$b" | grep -qx 'kernel=u-boot.bin' && check ok "[$b] starts u-boot" || check fail "[$b] u-boot"
done
section pi5 | grep -qx 'armstub=RPI_EFI.fd' && check ok "[pi5] starts the UEFI firmware" || check fail "[pi5] UEFI"
expectEq "dtoverlay=mmc only under [pi4]" "1 1" "$(grep -c '^dtoverlay=mmc' "$C") $(section pi4 | grep -c '^dtoverlay=mmc')"
section pi2 | grep -q "disable-bt" && check fail "[pi2] has a Bluetooth line" || check ok "[pi2] has no Bluetooth line (the board has none)"
expectEq "file ends in [all]" "[all]" "$(grep '^\[' "$C" | tail -n 1)"
finish
