#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Package version, manifest, staging and build-packages.sh with a stub pkg.

# shellcheck disable=SC2015,SC2016
NAME=pkgbuild
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"
. "$REPO/scripts/lib/pkgversion.sh"
. "$REPO/scripts/lib/pkgmanifest.sh"
. "$REPO/scripts/components.conf"
. "$REPO/scripts/lib/pkgstage.sh"
releaseSet 15.1

# Versions: a tag, and a snapshot with the commit id of a real git archive.
expectEq "name" freebsd-rpi-wifi-kmod "$(pkgNameOf freebsd-rpi-wifi)"
expectEq "tag version" 0.22.20 "$(pkgVersionOf v0.22.20 /none)"
git init -q "$WORK/src" && echo x > "$WORK/src/f"
git -C "$WORK/src" add f
git -C "$WORK/src" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q -m c
sha=$(git -C "$WORK/src" rev-parse HEAD)
git -C "$WORK/src" archive --format=tar.gz HEAD > "$WORK/main.tar.gz"
expectEq "commit of archive" "$sha" "$(commitOfArchive "$WORK/main.tar.gz")"
expectEq "snapshot version" "0.0.20261211.g$(echo "$sha" | cut -c 1-7)" "$(PKG_DATE=20261211 pkgVersionOf main "$WORK/main.tar.gz")"
today=$(pkgVersionOf main "$WORK/main.tar.gz")
case $today in 0.0.[0-9]*.g*) check ok "snapshot date default" ;; *) check fail "snapshot date: $today" ;; esac
echo plain > "$WORK/plain"
gzip -c "$WORK/plain" > "$WORK/plain.gz"
err=$(pkgVersionOf main "$WORK/plain.gz" 2>&1) && check fail "no commit id accepted" || check ok "no commit id refused"
case $err in *"no commit id"*) check ok "no commit id message" ;; *) check fail "message: $err" ;; esac

# Manifest.
printf '/boot/modules/a.ko\n\n/boot/firmware/f.bin\n' > "$WORK/files"
pkgManifest freebsd-rpi-x-kmod 1.2.3 BSD2CLAUSE,CYPRESS "$WORK/files" > "$WORK/m.ucl"
expectIn "manifest name" "$WORK/m.ucl" 'name: "freebsd-rpi-x-kmod"'
expectIn "manifest abi" "$WORK/m.ucl" 'abi: "FreeBSD:15:aarch64"'
expectIn "manifest licences" "$WORK/m.ucl" 'licenses: ["BSD2CLAUSE","CYPRESS"]'
expectIn "manifest file" "$WORK/m.ucl" '"/boot/firmware/f.bin": "",'
expectIn "post-install kldxref" "$WORK/m.ucl" 'post-install: "kldxref /boot/modules"'
expectIn "post-deinstall kldxref" "$WORK/m.ucl" 'post-deinstall: "kldxref /boot/modules"'
expectEq "empty line skipped" 2 "$(grep -c '": "",' "$WORK/m.ucl")"

# Staging: fake cache, two repositories.
dir=$WORK/cache
repo=$REPO
mkdir -p "$dir/modules" "$dir/firmware" "$dir/firmware-bt"
echo ko > "$dir/modules/if_bwfm.ko"
echo ko > "$dir/modules/rp1x.ko"
echo fw > "$dir/firmware/wifi.bin"
echo bt > "$dir/firmware-bt/BCM.hcd"
printf 'freebsd-rpi-wifi if_bwfm.ko\nfreebsd-rpi-rp1 rp1x.ko\n' > "$dir/modules.map"
stagePackage freebsd-rpi-wifi "$WORK/w" "$WORK/w.files" && check ok "wifi staged" || check fail "wifi staged"
expectFile "wifi module" "$WORK/w/boot/modules/if_bwfm.ko"
expectFile "wifi firmware" "$WORK/w/boot/firmware/wifi.bin"
expectFile "wifi licence" "$WORK/w/usr/local/share/licenses/freebsd-rpi-wifi-kmod/wifi-firmware/LICENCE.cypress"
expectFile "driver licence" "$WORK/w/usr/local/share/licenses/freebsd-rpi-wifi-kmod/freebsd-rpi/LICENCE"
[ ! -e "$WORK/w/boot/modules/rp1x.ko" ] && check ok "other repository's module left out" || check fail "foreign module"
expectIn "wifi file list" "$WORK/w.files" /boot/firmware/wifi.bin
echo "BSD2CLAUSE,CYPRESS,SYNAPTICS" > "$WORK/want"
expectEq "licence names" "$(cat "$WORK/want")" "$(pkgLicenceField freebsd-rpi-wifi 2)"
stagePackage freebsd-rpi-bt "$WORK/b" "$WORK/b.files" && check fail "bt without module" || check ok "no module: refused"
echo "freebsd-rpi-bt BCM.ko" >> "$dir/modules.map"
echo ko > "$dir/modules/BCM.ko"
stagePackage freebsd-rpi-bt "$WORK/b" "$WORK/b.files"
expectFile "bt firmware" "$WORK/b/usr/local/share/rpibt/firmware/BCM.hcd"
stagePackage freebsd-rpi-rp1 "$WORK/r" "$WORK/r.files"
expectEq "rp1 has no firmware" 0 "$(grep -c firmware "$WORK/r.files")"

# build-packages.sh with a stub pkg create .
printf 'freebsd-rpi-wifi 0.22.20\nfreebsd-rpi-rp1 0.1.0\nfreebsd-rpi-bt 0.0.1\n' > "$dir/versions"
BIN=$WORK/bin
stub "$BIN" pkg 'while [ "$1" != -o ]; do shift; done; echo "$*" >> "$LOG"'
LOG=$WORK/pkg.log
export LOG
mkdir -p "$WORK/cache2/15.1"
cp -R "$dir"/* "$WORK/cache2/15.1/"
for r in audio soc fan; do echo "freebsd-rpi-$r $r.ko" >> "$WORK/cache2/15.1/modules.map"; echo "freebsd-rpi-$r 0.0.1" >> "$WORK/cache2/15.1/versions"; echo ko > "$WORK/cache2/15.1/modules/$r.ko"; done
env PATH="$BIN:$PATH" CACHE="$WORK/cache2" WORK="$WORK/w2" OUT="$WORK/out" sh "$REPO/scripts/build-packages.sh" 15.1 > "$WORK/bp.out" 2>&1 && check ok "build-packages runs" || { check fail "build-packages"; cat "$WORK/bp.out"; }
expectEq "six create calls" 6 "$(wc -l < "$LOG")"
expectIn "wifi version in manifest" "$WORK/w2/pkg-15.1/freebsd-rpi-wifi-kmod.ucl" 'version: "0.22.20"'
sh "$REPO/scripts/build-packages.sh" 14.3 > /dev/null 2>&1 && check fail "bad release" || check ok "bad release refused"
sh "$REPO/scripts/build-packages.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
finish
