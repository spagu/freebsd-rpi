#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Image side of the package repository, signing key script, publish-repo.sh.

# shellcheck disable=SC2015,SC2016
NAME=pkgrepo
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"
. "$REPO/scripts/components.conf"
. "$REPO/scripts/lib/pkgimage.sh"
releaseSet 15.1
repo=$WORK/repo
mkdir -p "$repo/files/keys"
cp -R "$REPO/files/pkg" "$repo/files/pkg"
conf=$WORK/root/usr/local/etc/pkg/repos/freebsd-rpi.conf

# Without a key: warning, nothing staged; a release build stops.
out=$(stagePkgRepo "$WORK/root" 2>&1) && check ok "no key: continues" || check fail "no key"
case $out in *warning*) check ok "no key: warning" ;; *) check fail "no key warning" ;; esac
[ ! -e "$conf" ] && check ok "no key: no conf" || check fail "conf without key"
(RELEASE_BUILD=1 stagePkgRepo "$WORK/root") > /dev/null 2>&1 && check fail "release build without key" || check ok "release build without key stops"

# Default URL.
echo pub > "$repo/files/keys/freebsd-rpi.pub"
stagePkgRepo "$WORK/root"
expectIn "default URL" "$conf" 'url: "https://freebsd.tradik.com/m/ports/${ABI}/kmods_1"'
expectIn "pubkey signature" "$conf" 'signature_type: "pubkey"'
expectIn "key path in conf" "$conf" 'pubkey: "/usr/local/etc/pkg/keys/freebsd-rpi.pub"'
expectFile "public key staged" "$WORK/root/usr/local/etc/pkg/keys/freebsd-rpi.pub"

# Non-default URLs: https host, local directory.
PKG_REPO_URL='https://mirror.example/pkg/${ABI}/@KMODS@' stagePkgRepo "$WORK/root"
expectIn "custom https URL" "$conf" 'url: "https://mirror.example/pkg/${ABI}/kmods_1"'
PKG_REPO_URL='file:///mnt/usb/${ABI}/kmods_9' stagePkgRepo "$WORK/root"
expectIn "file URL" "$conf" 'url: "file:///mnt/usb/${ABI}/kmods_9"'
releaseSet 15.2
expectEq "15.2 uses kmods_2" "https://freebsd.tradik.com/m/ports/\${ABI}/kmods_2" "$(pkgRepoUrlFor)"
releaseSet 15.1

# Update tool staging.
cp "$REPO/files/freebsd-rpi-update" "$REPO/files/freebsd-rpi-update.8" "$repo/files/"
stageUpdateTool "$WORK/root"
[ -x "$WORK/root/usr/local/sbin/freebsd-rpi-update" ] && check ok "tool executable" || check fail "tool"
expectFile "man page" "$WORK/root/usr/local/share/man/man8/freebsd-rpi-update.8"

# make-signing-key.sh: throwaway key, modes, refusal to overwrite.
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/priv.key" -p "$WORK/k/pub.pub" > /dev/null && check ok "key created" || check fail "key create"
expectEq "private key mode" 600 "$(stat -c %a "$WORK/k/priv.key" 2> /dev/null || stat -f %Lp "$WORK/k/priv.key")"
expectIn "public key PEM" "$WORK/k/pub.pub" "BEGIN PUBLIC KEY"
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/priv.key" -p "$WORK/k/other.pub" > /dev/null 2>&1 && check fail "overwrote private" || check ok "private key not overwritten"
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/other.key" -p "$WORK/k/pub.pub" > /dev/null 2>&1 && check fail "overwrote public" || check ok "public key not overwritten"
[ ! -e "$WORK/k/other.key" ] && check ok "nothing written on refusal" || check fail "partial write"
sh "$REPO/scripts/make-signing-key.sh" -z > /dev/null 2>&1 && check fail "bad option" || check ok "bad option refused"

# publish-repo.sh with a stub pkg repo.
BIN=$WORK/bin
stub "$BIN" pkg 'echo "$*" > "$LOG"; echo meta > "$2/meta.conf"'
LOG=$WORK/pkg.log
export LOG
mkdir -p "$WORK/out/packages/15.1"
: > "$WORK/out/packages/15.1/freebsd-rpi-wifi-kmod-0.22.20.pkg"
run() { PATH=$BIN:$PATH OUT=$WORK/out "$@" sh "$REPO/scripts/publish-repo.sh" 15.1; }
env | grep -q '^SIGNING_KEY=' && unset SIGNING_KEY
run env > /dev/null 2>&1 && check fail "no key accepted" || check ok "no signing key stops"
run env SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check ok "publish runs" || check fail "publish"
tree=$WORK/out/site/FreeBSD:15:aarch64/kmods_1
expectFile "package in tree" "$tree/All/freebsd-rpi-wifi-kmod-0.22.20.pkg"
expectFile "meta.conf" "$tree/meta.conf"
expectIn "pkg repo got the key" "$LOG" "$WORK/k/priv.key"
expectIn "index lists package" "$WORK/out/site/index.html" "<li><code>freebsd-rpi-wifi-kmod-0.22.20.pkg</code></li>"
expectIn "index GTM placeholder" "$WORK/out/site/index.html" "GTM-XXXXXXX"
expectIn "index description meta" "$WORK/out/site/index.html" 'name="description"'
tar -tzf "$WORK/out/pkg-repo.tar.gz" > "$WORK/asset.lst"
expectFile "release asset" "$WORK/out/pkg-repo.tar.gz"
expectIn "asset holds the tree relative to /m/ports" "$WORK/asset.lst" "./FreeBSD:15:aarch64/kmods_1/meta.conf"
rm -rf "$WORK/out/packages"
run env SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check fail "no packages accepted" || check ok "no packages stops"
sh "$REPO/scripts/publish-repo.sh" 14.3 > /dev/null 2>&1 && check fail "bad release" || check ok "bad release refused"
sh "$REPO/scripts/publish-repo.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
finish
