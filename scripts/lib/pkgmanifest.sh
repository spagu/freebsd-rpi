#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Manifest of a driver package for "pkg create -M".  Sourced, never run.
# Uses relAbi (releaseSet).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# pkgManifest NAME VERSION LICENCES FILELIST: the UCL manifest on stdout.
# LICENCES is comma separated; FILELIST holds one absolute path per line
# (checksums are left empty: pkg create computes them from the root).
pkgManifest() {
	pmLic=$(echo "$3" | sed 's/[^,]*/"&"/g')
	cat <<MANIFEST
name: "$1"
version: "$2"
origin: "sysutils/$1"
comment: "freebsd-rpi driver modules ($1)"
maintainer: "spagu@users.noreply.github.com"
www: "https://github.com/spagu/freebsd-rpi"
abi: "$relAbi"
prefix: "/usr/local"
desc: "Kernel modules and firmware of a freebsd-rpi driver repository, built against the kernel of FreeBSD $relMajor.$relMinor."
licenses: [$pmLic]
licenselogic: "multi"
categories: ["kld"]
files: {
MANIFEST
	while read -r pmPath; do
		[ -n "$pmPath" ] && printf '  "%s": "",\n' "$pmPath"
	done < "$4"
	cat <<MANIFEST
}
scripts: {
  post-install: "kldxref /boot/modules"
  post-deinstall: "kldxref /boot/modules"
}
MANIFEST
}
