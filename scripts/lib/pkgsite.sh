#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The published tree: index page and the ports archive.  Sourced, never run.
# Uses repo (repository root).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# writeIndex SITE: index.html from files/pages/index.html, with the packages
# of every ABI below SITE listed in place of @PACKAGES@.
writeIndex() {
	wiList=$(mktemp)
	(cd "$1" && find . -path '*/All/*.pkg' ! -name '._*' | sed 's|^\./||' | sort | sed 's|.*|<li><code>&</code></li>|') > "$wiList"
	sed -e "/@PACKAGES@/{" -e "r $wiList" -e d -e "}" "$repo/files/pages/index.html" > "$1/index.html"
	rm -f "$wiList"
}

# packPorts SITE: freebsd-rpi-ports.tar.gz of SITE/ports (top directory
# "ports") and its SHA-256 file, both next to the tree.
packPorts() {
	tar -czf "$1/freebsd-rpi-ports.tar.gz" -C "$1" ports
	echo "$(sha256Of "$1/freebsd-rpi-ports.tar.gz")  freebsd-rpi-ports.tar.gz" > "$1/freebsd-rpi-ports.tar.gz.sha256"
}
