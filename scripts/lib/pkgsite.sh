#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# index.html of the published repository tree.  Sourced, never run.  Uses
# repo (repository root).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# writeIndex SITE TREE: index.html from files/pages/index.html, with the
# package files of TREE/All listed in place of @PACKAGES@.
writeIndex() {
	wiList=$(mktemp)
	(cd "$2/All" && find . -name '*.pkg' | sed 's|^\./||' | sort | sed 's|.*|<li><code>&</code></li>|') > "$wiList"
	sed -e "/@PACKAGES@/{" -e "r $wiList" -e d -e "}" "$repo/files/pages/index.html" > "$1/index.html"
	rm -f "$wiList"
}
