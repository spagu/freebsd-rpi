# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Helpers shared by the build scripts.  Sourced, never run.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# macOS bsdtar stores extended attributes as AppleDouble "._name" files in
# the archives it writes (the published repository had them); never write them.
COPYFILE_DISABLE=1
export COPYFILE_DISABLE

say() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# need COMMAND...: stop when a command the step uses is missing.
need() {
	for needCmd in "$@"; do
		command -v "$needCmd" > /dev/null 2>&1 || die "missing command: $needCmd"
	done
}

# removeTree DIR...: rm -rf for a tree that held a base system: pkg sets the
# schg flag on files such as /sbin/init and libc, which rm cannot remove.
removeTree() {
	for treeDir in "$@"; do
		[ -e "$treeDir" ] || continue
		chflags -R noschg "$treeDir" 2> /dev/null || true
		rm -rf "$treeDir"
	done
}

# sha256Of FILE: the SHA-256 of FILE, on FreeBSD (sha256), Linux (sha256sum) or macOS (shasum).
sha256Of() {
	if command -v sha256 > /dev/null 2>&1; then
		sha256 -q "$1"
	elif command -v sha256sum > /dev/null 2>&1; then
		sha256sum "$1" | cut -d ' ' -f 1
	else
		shasum -a 256 "$1" | cut -d ' ' -f 1
	fi
}

# fetchChecked URL FILE SHA256: download unless FILE already has SHA256;
# stop when the download does not match.
fetchChecked() {
	if [ -f "$2" ] && [ "$(sha256Of "$2")" = "$3" ]; then
		return 0
	fi
	mkdir -p "$(dirname "$2")"
	fetch -q -o "$2.part" "$1" || die "download failed: $1"
	[ "$(sha256Of "$2.part")" = "$3" ] || { rm -f "$2.part"; die "checksum mismatch: $1"; }
	mv "$2.part" "$2"
}

# fetchSource URL FILE SUM: download a source archive.  A SUM is checked
# (fetchChecked); "-" means unpinned: warn, or stop when RELEASE_BUILD=1,
# because an unpinned ref is not reproducible.
fetchSource() {
	if [ "$3" != "-" ]; then
		fetchChecked "$1" "$2" "$3"
		return 0
	fi
	[ "${RELEASE_BUILD:-0}" != 1 ] || die "unpinned source in a release build (RELEASE_BUILD=1): $1"
	printf 'warning: unpinned, unchecked source: %s\n' "$1" >&2
	mkdir -p "$(dirname "$2")"
	fetch -q -o "$2" "$1" || die "download failed: $1"
}

# writeRepos DIR: pkg repository files for the release set by releaseSet:
# FreeBSD-base (pkgbase of this release) and FreeBSD-ports (quarterly).
writeRepos() {
	mkdir -p "$1"
	cat > "$1/FreeBSD.conf" <<REPOS
FreeBSD-ports: {
  url: "pkg+https://pkg.FreeBSD.org/$relAbi/quarterly",
  mirror_type: "srv",
  signature_type: "fingerprints",
  fingerprints: "/usr/share/keys/pkg",
  enabled: yes
}
FreeBSD-base: {
  url: "$relBaseUrl",
  mirror_type: "srv",
  signature_type: "fingerprints",
  fingerprints: "/usr/share/keys/pkgbase-$relMajor",
  enabled: yes
}
REPOS
}

# pkgFor DIR ARGS...: pkg for the aarch64 ABI of the release, with the
# repositories and package cache under DIR (the release cache).  The caller
# names the database: PKG_DBDIR for downloads, -r ROOT for installs.
pkgFor() {
	pkgDir=$1
	shift
	pkg -R "$pkgDir/repos" -o ABI="$relAbi" -o IGNORE_OSVERSION=yes \
	    -o ASSUME_ALWAYS_YES=yes \
	    -o PKG_CACHEDIR="$pkgDir/pkg" "$@"
}

# pkgRootPrepare DIR ROOT: make ROOT ready for "pkgFor DIR -r ROOT install -r
# FreeBSD-base": pkg looks for the signing keys and the repository catalogue
# under ROOT, so copy the keys of the release there and update the catalogue
# of FreeBSD-base into ROOT/var/db/pkg.
pkgRootPrepare() {
	mkdir -p "$2/usr/share/keys"
	cp -R "${KEYS_DIR:-/usr/share/keys}/pkgbase-$relMajor" "$2/usr/share/keys/"
	pkgFor "$1" -r "$2" update -r FreeBSD-base
}
