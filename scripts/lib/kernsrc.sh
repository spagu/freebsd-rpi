#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Kernel sources of the release for building modules.  Sourced, never run.
# Needs common.sh and releaseSet (relAbi, relMajor).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# kernelSources DIR: install the FreeBSD-src-sys package of the release (and
# ABI) into DIR/src once, so a module matches the kernel of the release.
# Sets ksBase (the /usr/src of that root, SRC_BASE for ports) and ksSysDir.
kernelSources() {
	ksRoot=$1/src
	if [ ! -d "$ksRoot/usr/src/sys/kern" ]; then
		writeRepos "$1/repos"
		pkgRootPrepare "$1" "$ksRoot"
		pkgFor "$1" -r "$ksRoot" install -r FreeBSD-base FreeBSD-src-sys
	fi
	ksBase=$(cd "$ksRoot/usr/src" && pwd)
	ksSysDir=$ksBase/sys
}
