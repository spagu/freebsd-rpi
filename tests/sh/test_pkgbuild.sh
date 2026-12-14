#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# build-packages.sh from the ports overlay with stub git, pkg and make.

# shellcheck disable=SC2015,SC2016
NAME=pkgbuild
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"

# The ABI follows PKG_ARCH (aarch64 unless a build machine says amd64).
releaseSet 15.1
expectEq "default ABI" FreeBSD:15:aarch64 "$relAbi"
PKG_ARCH=amd64 releaseSet 15.1
expectEq "amd64 ABI" FreeBSD:15:amd64 "$(PKG_ARCH=amd64 releaseSet 15.1 && echo "$relAbi")"

portsFixture
BIN=$WORK/bin
LOG=$WORK/calls.log
SERVE=$WORK/serve
export LOG SERVE
stub "$BIN" fetch 'cp "$SERVE/$(basename "$4")" "$3"'
# pkg: an install into a root leaves kernel sources in it.
stub "$BIN" pkg 'while [ $# -gt 0 ]; do [ "$1" = -r ] && case $2 in /*) mkdir -p "$2/usr/src/sys/kern" ;; esac; shift; done; exit 0'
stub "$BIN" git 'echo "git $*" >> "$LOG"; for last; do :; done; mkdir -p "$last/Mk"; : > "$last/Mk/bsd.port.mk"'
# make: logs, and builds a package named after the port into PKGREPOSITORY.
stub "$BIN" make 'echo "make $* OVERLAYS=$OVERLAYS" >> "$LOG"
for a; do case $a in PKGREPOSITORY=*) repo=${a#PKGREPOSITORY=} ;; esac; done
[ -z "${MAKE_FAIL:-}" ] || exit 1
[ -n "${MAKE_NOPKG:-}" ] || { mkdir -p "$repo"; : > "$repo/$(basename "$2")-1.pkg"; }'
mkdir -p "$WORK/keys/pkgbase-15"
run() { out=$(env PATH="$BIN:$PATH" KEYS_DIR="$WORK/keys" CACHE="$WORK/cache" WORK="$WORK/w" OUT="$WORK/out" "$@" sh "$WORK/s/build-packages.sh" 15.1 2>&1) && status=0 || status=$?; }

# aarch64: the Pi port only; ports tree cloned at the branch of ports.conf.
run PKG_ARCH=aarch64
expectEq "build-packages runs (aarch64)" 0 "$status"
expectIn "ports tree cloned at the quarterly branch" "$LOG" "git clone -q --depth 1 -b 2099Q1 https://example.invalid/ports.git"
expectEq "one port built for aarch64" 1 "$(grep -c '^make ' "$LOG")"
expectIn "port built with make package" "$LOG" "a-kmod PORTSDIR=$WORK/cache/15.1/ports-2099Q1"
expectIn "overlay given as OVERLAYS" "$LOG" "OVERLAYS=$WORK/w/pkg-15.1/overlay"
expectIn "kernel sources as SRC_BASE" "$LOG" "SRC_BASE=$WORK/cache/15.1/src/usr/src"
expectIn "packages collected in out" "$LOG" "PKGREPOSITORY=$WORK/out/packages/15.1 package"
expectIn "PACKAGES names an existing directory (else no copy to PKGREPOSITORY)" "$LOG" "PACKAGES=$WORK/w/pkg-15.1/packages PKGREPOSITORY"
expectFile "package in out" "$WORK/out/packages/15.1/a-kmod-1.pkg"
expectFile "overlay kept for publishing" "$WORK/out/ports/net/a-kmod/Makefile"
expectFile "all ports in the published overlay" "$WORK/out/ports/audio/b-kmod/Makefile"

# amd64: the laptop port; the cached ports tree is not cloned again.
: > "$LOG"
run PKG_ARCH=amd64
expectEq "build-packages runs (amd64)" 0 "$status"
expectIn "laptop port built" "$LOG" "b-kmod PORTSDIR="
expectEq "no second clone" 0 "$(grep -c '^git ' "$LOG")"

# The architecture defaults to uname -p.
stub "$BIN" uname 'echo amd64'
: > "$LOG"
run
expectIn "uname -p picks the ports" "$LOG" "b-kmod PORTSDIR="

# Failures: a make that fails, no package, an overlay that disagrees with
# components.conf, a bad release, no arguments.
run PKG_ARCH=aarch64 MAKE_FAIL=1
expectEq "failing make stops" 1 "$status"
case $out in *"building net/a-kmod failed"*) check ok "make failure message" ;; *) check fail "message: $out" ;; esac
run PKG_ARCH=aarch64 MAKE_NOPKG=1
expectEq "no package stops" 1 "$status"
sed -i.bak 's|^driversRef=.*|driversRef=v2.0.0|' "$WORK/s/components.conf"
run PKG_ARCH=aarch64
expectEq "overlay against components.conf" 1 "$status"
case $out in *"does not match components.conf"*) check ok "mismatch message" ;; *) check fail "message: $out" ;; esac
sh "$REPO/scripts/build-packages.sh" 14.3 > /dev/null 2>&1 && check fail "bad release" || check ok "bad release refused"
sh "$REPO/scripts/build-packages.sh" > /dev/null 2>&1 && check fail "no args" || check ok "no args refused"
finish
