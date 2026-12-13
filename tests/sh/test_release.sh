#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/release.sh: the release table.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=release
. "$(dirname "$0")/lib.sh"
. "$REPO/scripts/lib/release.sh"

releaseSet 15.1
expectEq "15.1 major" 15 "$relMajor"
expectEq "15.1 minor" 1 "$relMinor"
expectEq "15.1 ABI" FreeBSD:15:aarch64 "$relAbi"
expectEq "15.1 base URL" pkg+https://pkg.FreeBSD.org/FreeBSD:15:aarch64/base_release_1 "$relBaseUrl"
expectEq "15.1 module repository" kmods_1 "$relKmods"

expectEq "15.1 tag" 15.1 "$relTag"
expectEq "15.1 base packages signed with the pkgbase key" pkgbase-15 "$relBaseKeys"
expectEq "15.1 boot packages from quarterly" pkg+https://pkg.FreeBSD.org/FreeBSD:15:aarch64/quarterly "$relPortsUrl"

# armv7: its own tag, boot packages from latest, only releases with base packages.
PKG_ARCH=armv7
releaseSet 15.1
expectEq "armv7 ABI" FreeBSD:15:armv7 "$relAbi"
expectEq "armv7 tag" armv7-15.1 "$relTag"
expectEq "armv7 base URL" pkg+https://pkg.FreeBSD.org/FreeBSD:15:armv7/base_release_1 "$relBaseUrl"
expectEq "armv7 base packages signed with the ports key" pkg "$relBaseKeys"
expectEq "armv7 boot packages from latest" pkg+https://pkg.FreeBSD.org/FreeBSD:15:armv7/latest "$relPortsUrl"
err=$(releaseSet 15.2 2>&1) && status=0 || status=$?
expectEq "armv7 15.2 refused" 1 "$status"
case $err in "no armv7 base packages for 15.2"*) check ok "armv7 15.2 message" ;; *) check fail "armv7 message: $err" ;; esac
unset PKG_ARCH

releaseSet 15.2
expectEq "15.2 shares the ABI of 15" FreeBSD:15:aarch64 "$relAbi"
expectEq "15.2 module repository" kmods_2 "$relKmods"

releaseSet 16.0
expectEq "16.0 ABI" FreeBSD:16:aarch64 "$relAbi"
expectEq "16.0 is a snapshot: base_latest" pkg+https://pkg.FreeBSD.org/FreeBSD:16:aarch64/base_latest "$relBaseUrl"
expectEq "16.0 ports from latest" pkg+https://pkg.FreeBSD.org/FreeBSD:16:aarch64/latest "$relPortsUrl"
expectEq "16.0 keys of pkg" pkg "$relBaseKeys"
expectEq "16.0 module repository" kmods_latest "$relKmods"
(PKG_ARCH=armv7 && releaseSet 16.0 2> /dev/null) && check fail "16.0 armv7 refused" || check ok "16.0 armv7 refused"
releaseSet 15.1
expectEq "15.1 after 16.0: base_release_1 again" pkg+https://pkg.FreeBSD.org/FreeBSD:15:aarch64/base_release_1 "$relBaseUrl"
expectEq "15.1 after 16.0: pkgbase keys" pkgbase-15 "$relBaseKeys"

for bad in 14.3 15 15.10 "" 1x.1; do
	err=$(releaseSet "$bad" 2>&1) && status=0 || status=$?
	expectEq "'$bad' refused" 1 "$status"
	case $err in "unsupported release: $bad "*) check ok "'$bad' message" ;; *) check fail "'$bad' message: $err" ;; esac
done
finish
