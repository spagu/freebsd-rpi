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
cp "$REPO/files/freebsd-rpi-update" "$REPO/files/freebsd-rpi-update.8" "$REPO/files/freebsd-rpi-check" "$REPO/files/freebsd-rpi-check.8" "$repo/files/"
stageUpdateTool "$WORK/root"
[ -x "$WORK/root/usr/local/sbin/freebsd-rpi-update" ] && check ok "tool executable" || check fail "tool"
expectFile "man page" "$WORK/root/usr/local/share/man/man8/freebsd-rpi-update.8"
expectFile "board check" "$WORK/root/usr/local/sbin/freebsd-rpi-check"
expectFile "man page of the board check" "$WORK/root/usr/local/share/man/man8/freebsd-rpi-check.8"

# make-signing-key.sh: throwaway key, modes, refusal to overwrite.
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/priv.key" -p "$WORK/k/pub.pub" > /dev/null && check ok "key created" || check fail "key create"
expectEq "private key mode" 600 "$(stat -c %a "$WORK/k/priv.key" 2> /dev/null || stat -f %Lp "$WORK/k/priv.key")"
expectIn "public key PEM" "$WORK/k/pub.pub" "BEGIN PUBLIC KEY"
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/priv.key" -p "$WORK/k/other.pub" > /dev/null 2>&1 && check fail "overwrote private" || check ok "private key not overwritten"
sh "$REPO/scripts/make-signing-key.sh" -k "$WORK/k/other.key" -p "$WORK/k/pub.pub" > /dev/null 2>&1 && check fail "overwrote public" || check ok "public key not overwritten"
[ ! -e "$WORK/k/other.key" ] && check ok "nothing written on refusal" || check fail "partial write"
sh "$REPO/scripts/make-signing-key.sh" -z > /dev/null 2>&1 && check fail "bad option" || check ok "bad option refused"

# publish-repo.sh with a stub pkg repo: one archive per machine.
BIN=$WORK/bin
stub "$BIN" pkg 'echo "$*" > "$LOG"; echo meta > "$2/meta.conf"'
LOG=$WORK/pkg.log
export LOG
mkdir -p "$WORK/out/packages/15.1" "$WORK/out/ports/net/freebsd-rpi-wifi-kmod"
: > "$WORK/out/packages/15.1/freebsd-rpi-wifi-kmod-0.22.20.pkg"
echo 'PORTNAME=	freebsd-rpi-wifi-kmod' > "$WORK/out/ports/net/freebsd-rpi-wifi-kmod/Makefile"
run() { PATH=$BIN:$PATH OUT=$WORK/out "$@" sh "$REPO/scripts/publish-repo.sh" 15.1; }
env | grep -q '^SIGNING_KEY=' && unset SIGNING_KEY
run env PKG_ARCH=aarch64 > /dev/null 2>&1 && check fail "no key accepted" || check ok "no signing key stops"
run env PKG_ARCH=aarch64 SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check ok "publish runs" || check fail "publish"
tree=$WORK/out/site/FreeBSD:15:aarch64/kmods_1
expectFile "package in tree" "$tree/All/freebsd-rpi-wifi-kmod-0.22.20.pkg"
expectFile "meta.conf" "$tree/meta.conf"
expectIn "pkg repo got the key" "$LOG" "$WORK/k/priv.key"
tar -tzf "$WORK/out/pkg-repo-aarch64.tar.gz" > "$WORK/asset.lst"
expectIn "archive holds the ABI tree" "$WORK/asset.lst" "FreeBSD:15:aarch64/kmods_1/meta.conf"
expectIn "archive holds the ports overlay" "$WORK/asset.lst" "ports/net/freebsd-rpi-wifi-kmod/Makefile"
mv "$WORK/out/packages/15.1/freebsd-rpi-wifi-kmod-0.22.20.pkg" "$WORK/out/packages/15.1/sst-panel-0.69.3.pkg"
run env PKG_ARCH=amd64 SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check ok "publish runs (amd64)" || check fail "publish amd64"
expectFile "amd64 archive" "$WORK/out/pkg-repo-amd64.tar.gz"
expectFile "amd64 tree" "$WORK/out/site/FreeBSD:15:amd64/kmods_1/All/sst-panel-0.69.3.pkg"
mv "$WORK/out/ports" "$WORK/out/ports.away"
run env SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check fail "no ports accepted" || check ok "no ports overlay stops"
mv "$WORK/out/ports.away" "$WORK/out/ports"

# publish-release.sh: merge, ports archive with SHA-256, index, gh calls.
stub "$BIN" gh 'echo "gh $*" >> "$GHLOG"; case $* in "release view"*) [ -z "${HAVE_RELEASE:-}" ] || exit 0; exit 1 ;; esac'
GHLOG=$WORK/gh.log
export GHLOG
pr() { PATH=$BIN:$PATH OUT=$WORK/out "$@" sh "$REPO/scripts/publish-release.sh" "$TAGARG"; }
TAGARG=pkg-20261211
pr env > /dev/null 2>&1 && check ok "publish-release runs" || check fail "publish-release"
tar -tzf "$WORK/out/pkg-repo.tar.gz" > "$WORK/all.lst"
expectIn "merged: Pi tree" "$WORK/all.lst" "FreeBSD:15:aarch64/kmods_1/meta.conf"
expectIn "merged: laptop tree" "$WORK/all.lst" "FreeBSD:15:amd64/kmods_1/meta.conf"
expectIn "ports browsable" "$WORK/all.lst" "ports/net/freebsd-rpi-wifi-kmod/Makefile"
expectIn "ports tarball" "$WORK/all.lst" "freebsd-rpi-ports.tar.gz"
site=$WORK/out/site-merged
tar -tzf "$site/freebsd-rpi-ports.tar.gz" | grep -q '^ports/net/freebsd-rpi-wifi-kmod/Makefile$' && check ok "ports tarball content" || check fail "ports tarball content"
expectEq "ports tarball SHA-256 file" "$(sha256Of "$site/freebsd-rpi-ports.tar.gz")  freebsd-rpi-ports.tar.gz" "$(cat "$site/freebsd-rpi-ports.tar.gz.sha256")"
expectIn "index lists the Pi package" "$site/index.html" "FreeBSD:15:aarch64/kmods_1/All/"
# writeIndex skips AppleDouble "._" files a macOS tar may have left in the tree.
mkdir -p "$WORK/wi/FreeBSD:15:aarch64/kmods_1/All"
: > "$WORK/wi/FreeBSD:15:aarch64/kmods_1/All/a-1.pkg"
: > "$WORK/wi/FreeBSD:15:aarch64/kmods_1/All/._a-1.pkg"
(repo=$REPO; . "$REPO/scripts/lib/common.sh"; . "$REPO/scripts/lib/pkgsite.sh"; writeIndex "$WORK/wi")
expectIn "writeIndex lists the package" "$WORK/wi/index.html" "All/a-1.pkg</code>"
grep -q 'All/\._a-1' "$WORK/wi/index.html" && check fail "index lists ._ files" || check ok "index skips macOS ._ files"
expectIn "index lists the laptop package" "$site/index.html" "<li><code>FreeBSD:15:amd64/kmods_1/All/sst-panel-0.69.3.pkg</code></li>"
expectIn "index GTM placeholder" "$site/index.html" "GTM-XXXXXXX"
expectIn "GTM gated by consent (ssg build check)" "$site/index.html" "<script type=\"text/plain\" data-consent-category=\"analytics\">"
expectIn "index description meta" "$site/index.html" 'name="description"'
expectIn "index names the machines" "$site/index.html" "Dell XPS 13 9343"
expectIn "index explains OVERLAYS" "$site/index.html" "OVERLAYS"
expectIn "release created" "$GHLOG" "gh release create pkg-20261211 $WORK/out/pkg-repo.tar.gz -R spagu/freebsd-raspberry"
expectIn "deploy started" "$GHLOG" "gh workflow run deploy.yml -R spagu/freebsd-raspberry --ref main"
: > "$GHLOG"
pr env HAVE_RELEASE=1 SITE_REPO=o/r > /dev/null 2>&1
expectIn "existing release: upload" "$GHLOG" "gh release upload pkg-20261211 $WORK/out/pkg-repo.tar.gz -R o/r --clobber"
: > "$GHLOG"
PATH=$BIN:$PATH OUT=$WORK/out sh "$REPO/scripts/publish-release.sh" -n pkg-1 > /dev/null 2>&1
expectEq "-n calls no gh" 0 "$(wc -l < "$GHLOG" | tr -d ' ')"
TAGARG=v1
pr env > /dev/null 2>&1 && check fail "bad tag accepted" || check ok "tag must be pkg-*"
sh "$REPO/scripts/publish-release.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
TAGARG=pkg-1
mkdir -p "$WORK/bare"
for c in sh tar mktemp sed find sort rm mkdir ls dirname cat cut head tr wc sha256sum; do ln -sf "$(command -v $c)" "$WORK/bare/$c"; done
PATH=$WORK/bare OUT=$WORK/out sh "$REPO/scripts/publish-release.sh" pkg-1 > /dev/null 2>&1 && check fail "no gh accepted" || check ok "gh is needed"
PATH=$BIN:$PATH OUT=$WORK/none sh "$REPO/scripts/publish-release.sh" pkg-1 > /dev/null 2>&1 && check fail "no archives accepted" || check ok "no archives stops"
rm -rf "$WORK/out/packages"
run env SIGNING_KEY="$WORK/k/priv.key" > /dev/null 2>&1 && check fail "no packages accepted" || check ok "no packages stops"
sh "$REPO/scripts/publish-repo.sh" 14.3 > /dev/null 2>&1 && check fail "bad release" || check ok "bad release refused"
sh "$REPO/scripts/publish-repo.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
finish
