#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/common.sh with stub fetch/pkg/sha256: no network.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=common
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"
expectEq "COPYFILE_DISABLE exported (no ._ files from macOS tar)" 1 "$(sh -c 'echo "${COPYFILE_DISABLE:-}"')"
BIN=$WORK/bin
PATH=$BIN:$PATH

expectEq "say" "==> a b" "$(say a b)"
out=$( (die boom) 2>&1) && status=0 || status=$?
expectEq "die status" 1 "$status"
expectEq "die message" "error: boom" "$out"
out=$( (need sh no-such-cmd-xyz) 2>&1) || true
expectEq "need names the missing command" "error: missing command: no-such-cmd-xyz" "$out"
(need sh cat) && check ok "need passes for present commands" || check fail "need"

# sha256Of: sha256sum without sha256, sha256 -q when present.
printf 'abc' > "$WORK/abc"
abc=ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
if command -v sha256 > /dev/null 2>&1; then
	expectEq "sha256Of" "$abc" "$(sha256Of "$WORK/abc")"
else
	expectEq "sha256Of with sha256sum" "$abc" "$(sha256Of "$WORK/abc")"
	stub "$BIN" sha256 'echo fromSha256'
	expectEq "sha256Of prefers sha256" fromSha256 "$(sha256Of "$WORK/abc")"
	rm "$BIN/sha256"
	# macOS: neither sha256 nor sha256sum, shasum -a 256.
	hash -r
	mkdir -p "$WORK/mac"
	ln -s "$(command -v cut)" "$WORK/mac/cut"
	stub "$WORK/mac" shasum 'echo "fromShasum  $3"'
	expectEq "sha256Of falls back to shasum" fromShasum "$(PATH=$WORK/mac sha256Of "$WORK/abc")"
fi

# fetchChecked: stub fetch copies $SERVE/<basename of URL>.
SERVE=$WORK/serve
mkdir -p "$SERVE"
printf 'abc' > "$SERVE/good"
printf 'xyz' > "$SERVE/bad"
export SERVE
stub "$BIN" fetch 'echo "$4" >> "$SERVE/log"; cp "$SERVE/$(basename "$4")" "$3"'
(fetchChecked http://x/good "$WORK/d/good" "$abc") && check ok "fetchChecked downloads" || check fail "fetchChecked"
expectEq "fetchChecked content" abc "$(cat "$WORK/d/good")"
(fetchChecked http://x/good "$WORK/d/good" "$abc")
expectEq "fetchChecked skips a file with the right sum" 1 "$(wc -l < "$SERVE/log" | tr -d ' ')"
out=$( (fetchChecked http://x/bad "$WORK/d/bad" "$abc") 2>&1) && status=0 || status=$?
expectEq "fetchChecked mismatch status" 1 "$status"
expectEq "fetchChecked mismatch message" "error: checksum mismatch: http://x/bad" "$out"
[ ! -e "$WORK/d/bad" ] && [ ! -e "$WORK/d/bad.part" ] && check ok "no file left after a mismatch" || check fail "file left after mismatch"
stub "$BIN" fetch 'exit 1'
out=$( (fetchChecked http://x/none "$WORK/d/none" "$abc") 2>&1) || true
expectEq "fetchChecked download failure" "error: download failed: http://x/none" "$out"

# fetchSource: pinned sum ok, mismatch stops, unpinned warns, release stops.
stub "$BIN" fetch 'cp "$SERVE/$(basename "$4")" "$3"'
out=$( (fetchSource http://x/good "$WORK/s/good" "$abc") 2>&1) && status=0 || status=$?
expectEq "fetchSource pinned ok" "0 " "$status $out"
out=$( (fetchSource http://x/bad "$WORK/s/bad" "$abc") 2>&1) && status=0 || status=$?
expectEq "fetchSource mismatch stops" "1 error: checksum mismatch: http://x/bad" "$status $out"
out=$( (fetchSource http://x/good "$WORK/s/open" -) 2>&1) && status=0 || status=$?
expectEq "fetchSource unpinned warns" "0 warning: unpinned, unchecked source: http://x/good" "$status $out"
expectEq "fetchSource unpinned downloads" abc "$(cat "$WORK/s/open")"
out=$( (RELEASE_BUILD=1 fetchSource http://x/good "$WORK/s/rel" -) 2>&1) && status=0 || status=$?
expectEq "fetchSource unpinned stops in a release build" "1 error: unpinned source in a release build (RELEASE_BUILD=1): http://x/good" "$status $out"
[ ! -e "$WORK/s/rel" ] && check ok "release build downloads nothing" || check fail "release build downloaded"
stub "$BIN" fetch 'exit 1'
out=$( (fetchSource http://x/none "$WORK/s/none" -) 2>&1) && status=0 || status=$?
expectEq "fetchSource unpinned download failure" "1 warning: unpinned, unchecked source: http://x/none
error: download failed: http://x/none" "$status $out"

# writeRepos and pkgFor for 16.0.
releaseSet 16.0
writeRepos "$WORK/r/repos"
expectIn "ports repository" "$WORK/r/repos/FreeBSD.conf" 'url: "pkg+https://pkg.FreeBSD.org/FreeBSD:16:aarch64/quarterly"'
expectIn "base repository" "$WORK/r/repos/FreeBSD.conf" 'url: "pkg+https://pkg.FreeBSD.org/FreeBSD:16:aarch64/base_release_0"'
expectIn "base keys of the major" "$WORK/r/repos/FreeBSD.conf" 'fingerprints: "/usr/share/keys/pkgbase-16"'
stub "$BIN" pkg 'echo "$*"'
expectEq "pkgFor arguments" "-R $WORK/r/repos -o ABI=FreeBSD:16:aarch64 -o IGNORE_OSVERSION=yes -o ASSUME_ALWAYS_YES=yes -o PKG_CACHEDIR=$WORK/r/pkg update" \
    "$(pkgFor "$WORK/r" update)"

# pkgRootPrepare: keys of the release into the root, catalogue update there.
releaseSet 15.1
mkdir -p "$WORK/k/pkgbase-15"
echo key > "$WORK/k/pkgbase-15/trusted"
export WORK
stub "$BIN" pkg 'echo "$*" > "$WORK/pkg.args"'
KEYS_DIR=$WORK/k pkgRootPrepare "$WORK/r" "$WORK/root"
expectFile "pkgRootPrepare copies the keys" "$WORK/root/usr/share/keys/pkgbase-15/trusted"
expectIn "pkgRootPrepare updates the base catalogue in the root" "$WORK/pkg.args" "-r $WORK/root update -r FreeBSD-base"

# removeTree: flags cleared before rm; a missing tree is not an error.
stub "$BIN" chflags 'echo "$*" >> "$WORK/chflags.args"'
mkdir -p "$WORK/tree/sbin"
echo init > "$WORK/tree/sbin/init"
removeTree "$WORK/tree" "$WORK/no-such-tree"
expectIn "removeTree clears schg" "$WORK/chflags.args" "-R noschg $WORK/tree"
[ ! -e "$WORK/tree" ] && check ok "removeTree removes the tree" || check fail "removeTree left the tree"
expectEq "removeTree skips a missing tree" 1 "$(wc -l < "$WORK/chflags.args" | tr -d ' ')"
finish
