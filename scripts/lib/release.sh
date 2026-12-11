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

# releaseSet RELEASE: check RELEASE and set
#   relMajor   15
#   relMinor   1
#   relArch    aarch64 (PKG_ARCH: amd64 for the laptop packages)
#   relAbi     FreeBSD:15:aarch64
#   relBaseUrl pkg+https://pkg.FreeBSD.org/FreeBSD:15:aarch64/base_release_1
#   relKmods   kmods_1 (the module repository of this release)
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
	relAbi="FreeBSD:$relMajor:$relArch"
	relBaseUrl="pkg+https://pkg.FreeBSD.org/$relAbi/base_release_$relMinor"
	relKmods="kmods_$relMinor"
}
