#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Check the licence rule: every component of components.conf has its text in
# licences/ and its entry in licences/README.md; with STAGE, every file of the
# staging tree (STAGE/efi, the firmware and module directories of STAGE/root)
# matches a line of licences/manifest.  build-image.sh runs the same checks.
#
#   scripts/check-licences.sh            texts and entries only
#   scripts/check-licences.sh STAGE      also the staging tree, e.g. work/15.1
#
# Runs anywhere with a POSIX sh; exit status 1 on the first missing text or
# entry, or after listing every staged file without an entry.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
. "$here/lib/common.sh"
. "$here/lib/licences.sh"
# shellcheck source=components.conf
. "$here/components.conf"

[ $# -le 1 ] || die "usage: $0 [STAGE]"
checkLicences
if [ $# -eq 1 ]; then
	[ -d "$1" ] || die "no staging directory: $1"
	checkStaged "$1"
fi
say "licences: ok"
