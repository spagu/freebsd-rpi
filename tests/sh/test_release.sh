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

releaseSet 15.2
expectEq "15.2 shares the ABI of 15" FreeBSD:15:aarch64 "$relAbi"
expectEq "15.2 module repository" kmods_2 "$relKmods"

releaseSet 16.0
expectEq "16.0 ABI" FreeBSD:16:aarch64 "$relAbi"
expectEq "16.0 base URL" pkg+https://pkg.FreeBSD.org/FreeBSD:16:aarch64/base_release_0 "$relBaseUrl"

for bad in 14.3 15 15.10 "" 1x.1; do
	err=$(releaseSet "$bad" 2>&1) && status=0 || status=$?
	expectEq "'$bad' refused" 1 "$status"
	case $err in "unsupported release: $bad "*) check ok "'$bad' message" ;; *) check fail "'$bad' message: $err" ;; esac
done
finish
