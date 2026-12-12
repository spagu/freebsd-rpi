#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Package repository settings of the image.  Sourced, never run.  Uses repo
# (repository root), relKmods (releaseSet) and pkgRepoUrl (components.conf).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# Why /usr/local/etc/pkg/keys: /usr/local/etc/pkg is where pkg.conf(5) reads
# local additions (repos/*.conf), and base upgrades never touch it, unlike
# /usr/share/keys/pkg, which belongs to the base system.
pkgKeyPath=/usr/local/etc/pkg/keys/freebsd-rpi.pub

# pkgRepoUrlFor: the base URL: PKG_REPO_URL, else pkgRepoUrl, with @KMODS@
# replaced by the module repository of the release.
pkgRepoUrlFor() {
	echo "${PKG_REPO_URL:-$pkgRepoUrl}" | sed "s|@KMODS@|$relKmods|g"
}

# stagePkgRepo ROOT: freebsd-rpi.conf and the public key into ROOT.  Without
# files/keys/freebsd-rpi.pub (make-signing-key.sh not run yet) the repository
# is left out with a warning, because pkg would refuse an unsigned catalogue;
# RELEASE_BUILD=1 makes it an error.
stagePkgRepo() {
	if [ ! -s "$repo/files/keys/freebsd-rpi.pub" ]; then
		[ "${RELEASE_BUILD:-0}" != 1 ] || die "no files/keys/freebsd-rpi.pub (RELEASE_BUILD=1): run scripts/make-signing-key.sh"
		printf 'warning: no files/keys/freebsd-rpi.pub: image without the freebsd-rpi package repository\n' >&2
		return 0
	fi
	mkdir -p "$1/usr/local/etc/pkg/repos" "$1$(dirname "$pkgKeyPath")"
	sed "s|@URL@|$(pkgRepoUrlFor)|" "$repo/files/pkg/freebsd-rpi.conf.in" \
	    > "$1/usr/local/etc/pkg/repos/freebsd-rpi.conf"
	install -m 0444 "$repo/files/keys/freebsd-rpi.pub" "$1$pkgKeyPath"
}

# stageUpdateTool ROOT: freebsd-rpi-update, freebsd-rpi-check and their man pages.
stageUpdateTool() {
	mkdir -p "$1/usr/local/sbin" "$1/usr/local/share/man/man8"
	install -m 0555 "$repo/files/freebsd-rpi-update" "$1/usr/local/sbin/freebsd-rpi-update"
	install -m 0444 "$repo/files/freebsd-rpi-update.8" "$1/usr/local/share/man/man8/freebsd-rpi-update.8"
	install -m 0555 "$repo/files/freebsd-rpi-check" "$1/usr/local/sbin/freebsd-rpi-check"
	install -m 0444 "$repo/files/freebsd-rpi-check.8" "$1/usr/local/share/man/man8/freebsd-rpi-check.8"
}
