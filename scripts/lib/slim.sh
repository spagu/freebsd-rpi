# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Size of the image: what is dropped from the staged root before makefs, and
# the compressed copy for download.  Sourced by build-image.sh, never run.
#
# Environment: ROOT_FREE (free space makefs leaves in the root file system,
# default 5%: growfs gives the root the whole card at first boot, so free
# space in the image only makes the download bigger), COMPRESS (xz or none,
# default xz).

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# stageTrim ROOT: remove what pkg left in ROOT for the build only: the
# catalogue of the FreeBSD-base repository and the package cache.  The
# database of installed packages (local.sqlite) stays, so pkg can upgrade
# the base system on the board.
stageTrim() {
	rm -rf "$1/var/db/pkg/repos" "$1/var/cache/pkg"
	mkdir -p "$1/var/cache/pkg"
}

# rootFree: the -b and -f value of makefs for the root file system.
rootFree() { echo "${ROOT_FREE:-5%}"; }

# imageFinish OUT NAME: SHA-256 of OUT/NAME.img and, unless COMPRESS=none,
# OUT/NAME.img.xz (all cores, the original kept) with its own SHA-256.
# xz -9 needs about 670 MB per thread: the memory limit makes xz use fewer
# threads instead of running the build VM out of memory.
imageFinish() {
	(cd "$1" && sha256 -r "$2.img" > "$2.img.sha256")
	case ${COMPRESS:-xz} in
	none) return 0 ;;
	xz) ;;
	*) die "COMPRESS must be xz or none, not: $COMPRESS" ;;
	esac
	xz -T 0 --memlimit-compress=50% -9 -k -f "$1/$2.img"
	(cd "$1" && sha256 -r "$2.img.xz" > "$2.img.xz.sha256")
}
