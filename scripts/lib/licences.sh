# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Licence checks: no third-party file without its licence text and its
# entry (README rule "Third-party files and licences").  Sourced, never run.
# Uses repo (repository root) and licenceComponents (components.conf).
#
#   licences/<component>/LICENCE or LICENCE.<part>   the texts, as upstream
#   licences/README.md                               one section per component
#   licences/manifest                                image path glob -> component

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# hasLicenceText DIR: true when DIR holds a non-empty LICENCE or LICENCE.*.
hasLicenceText() {
	for licFile in "$1"/LICENCE "$1"/LICENCE.*; do
		[ -s "$licFile" ] && return 0
	done
	return 1
}

# checkLicences: every component has its texts and its README entry, and
# licences/ holds no directory that is not a component.
checkLicences() {
	licDir=$repo/licences
	for lc in $licenceComponents; do
		hasLicenceText "$licDir/$lc" || die "no licence text: licences/$lc/LICENCE"
		grep -q "licences/$lc/" "$licDir/README.md" 2> /dev/null ||
		    die "no entry for $lc in licences/README.md"
	done
	for licPath in "$licDir"/*/; do
		[ -d "$licPath" ] || continue
		lc=$(basename "$licPath")
		case " $licenceComponents " in
		*" $lc "*) ;;
		*) die "licences/$lc is not in licenceComponents" ;;
		esac
	done
}

# componentOf PATH: the component of the first manifest glob matching PATH
# (relative to the staging directory), or nothing.
componentOf() {
	while read -r licGlob licComp; do
		case $licGlob in '' | '#'*) continue ;; esac
		# shellcheck disable=SC2254 # the glob is the pattern
		case $1 in $licGlob) echo "$licComp"; return 0 ;; esac
	done < "$repo/licences/manifest"
}

# Directories of the staging tree whose files come from somewhere else; the
# rest of root/ is the FreeBSD base system, covered by licences/freebsd.
stagedDirs="efi root/boot/modules root/boot/firmware root/usr/local/share/rpibt/firmware"

# checkStaged STAGE: every file in the staged directories of STAGE (root/
# and efi/ of build-image.sh) matches a manifest glob of a known component.
# The copies of licences/ itself are skipped.  Lists every file in error.
checkStaged() {
	licBad=0
	for licSub in $stagedDirs; do
		[ -d "$1/$licSub" ] || continue
		for licFile in $(cd "$1" && find "$licSub" -type f ! -path 'efi/licences/*' | sort); do
			licComp=$(componentOf "$licFile")
			case " $licenceComponents " in
			*" ${licComp:-none} "*) ;;
			*)
				printf 'error: no licence entry for %s\n' "$licFile" >&2
				licBad=1
				;;
			esac
		done
	done
	[ "$licBad" -eq 0 ] || die "files without a licence entry in licences/manifest"
}
