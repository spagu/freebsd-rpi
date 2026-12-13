# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Release table: one FreeBSD release in, the names the build needs out.
# Sourced, never run.  The only place that knows which releases exist.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# Releases the build accepts, oldest first.
supportedReleases="15.1 15.2 16.0"
# Releases with base packages for armv7 (pkg.FreeBSD.org has no
# base_release_2 for it yet).
armv7Releases="15.1"
# Releases not out yet, built from the snapshots of CURRENT: their packages
# are in base_latest, latest and kmods_latest, signed with the ports key.
snapshotReleases="16.0"

# releaseSet RELEASE: check RELEASE and set
#   relMajor   15
#   relMinor   1
#   relArch    aarch64 (PKG_ARCH: armv7 for the 32-bit image, amd64 for the
#              laptop packages)
#   relTag     15.1, or armv7-15.1: names the cache and the image
#   relBaseKeys the directory below /usr/share/keys that signs the base
#              packages: pkgbase-15; pkg for armv7, whose base packages
#              carry the signature of the ports repository
#   relPortsUrl the repository of the boot packages: quarterly, or latest
#              for armv7, which has no quarterly one
#   relAbi     FreeBSD:15:aarch64
#   relBaseUrl pkg+https://pkg.FreeBSD.org/FreeBSD:15:aarch64/base_release_1
#   relKmods   kmods_1 (the module repository of this release)
# A release of snapshotReleases gets base_latest, latest, kmods_latest and
# the keys of pkg instead.
# Returns 1 with a message on stderr for a release not in the table.
releaseSet() {
	case " $supportedReleases " in
	*" $1 "*) ;;
	*)
		echo "unsupported release: $1 (supported: $supportedReleases)" >&2
		return 1
		;;
	esac
	relMajor=${1%%.*}
	relMinor=${1#*.}
	relArch=${PKG_ARCH:-aarch64}
	relTag=$1
	relPortsBranch=quarterly
	relBaseKeys=pkgbase-$relMajor
	relBaseBranch=base_release_$relMinor
	relKmods=kmods_$relMinor
	case " $snapshotReleases " in
	*" $1 "*)
		relPortsBranch=latest
		relBaseKeys=pkg
		relBaseBranch=base_latest
		relKmods=kmods_latest
		;;
	esac
	if [ "$relArch" = armv7 ]; then
		case " $armv7Releases " in
		*" $1 "*) ;;
		*)
			echo "no armv7 base packages for $1 (armv7: $armv7Releases)" >&2
			return 1
			;;
		esac
		relTag=armv7-$1
		relPortsBranch=latest
		relBaseKeys=pkg
	fi
	relAbi="FreeBSD:$relMajor:$relArch"
	relPortsUrl="pkg+https://pkg.FreeBSD.org/$relAbi/$relPortsBranch"
	relBaseUrl="pkg+https://pkg.FreeBSD.org/$relAbi/$relBaseBranch"
}
