# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# ssh public keys from the file rpi-full/authorized_keys on the FAT partition,
# checked and added to ~/.ssh/authorized_keys of one user at the first boot of
# the full image.  The FAT partition has no owners or modes, so anything on it
# is checked first: a size limit, only lines that are plain public keys, no
# key options, and a file that holds a private key is refused as a whole.
# Sourced by /etc/rc.d/rpi_keys; installed as
# /usr/local/share/freebsd-rpi/keys.sh.  Needs wc, tail, mktemp, chown, mv.

keysMaxFile=65536
keysMaxLine=8192

# keysLine LINE: LINE as "type blob [comment]" with single spaces when it is
# a public key of a type sshd takes, without options; status 1 otherwise.
# The blob is base64 and must start with the encoding of its type, so a line
# with the type and the key of two different keys is refused.
keysLine() {
	[ "${#1}" -le "$keysMaxLine" ] || return 1
	set -f
	# shellcheck disable=SC2086 # split into words on purpose
	set -- $1
	set +f
	[ $# -ge 2 ] || return 1
	case $1 in
	ssh-ed25519) klPrefix=AAAAC3NzaC1lZDI1NTE5 ;;
	ssh-rsa) klPrefix=AAAAB3NzaC1yc2 ;;
	ecdsa-sha2-nistp256) klPrefix=AAAAE2VjZHNhLXNoYTItbmlzdHAyNT ;;
	ecdsa-sha2-nistp384) klPrefix=AAAAE2VjZHNhLXNoYTItbmlzdHAzOD ;;
	ecdsa-sha2-nistp521) klPrefix=AAAAE2VjZHNhLXNoYTItbmlzdHA1Mj ;;
	sk-ssh-ed25519@openssh.com) klPrefix=AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29t ;;
	sk-ecdsa-sha2-nistp256@openssh.com) klPrefix=AAAAInNrLWVjZHNhLXNoYTItbmlzdHAyNTZAb3BlbnNzaC5jb2 ;;
	*) return 1 ;;
	esac
	case $2 in
	*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=]*) return 1 ;;
	"$klPrefix"?*) ;;
	*) return 1 ;;
	esac
	printf '%s' "$*"
}

# keysFilter FILE: the public keys of FILE, one per line, each key once.
# Blank lines and comments are left out; any other line is named on stderr
# and skipped.  A carriage return at the end of a line and a byte order mark
# at the start of the file (both from Windows editors) are dropped.  Status 1, and nothing printed, when FILE is missing (quiet),
# is not a regular file, is larger than keysMaxFile or holds a private key.
keysFilter() {
	[ -e "$1" ] || [ -L "$1" ] || return 1
	if [ -L "$1" ] || [ ! -f "$1" ]; then
		echo "$1: not a regular file, nothing installed" >&2
		return 1
	fi
	kfSize=$(wc -c < "$1")
	if [ "$((kfSize))" -gt "$keysMaxFile" ]; then
		echo "$1: larger than $keysMaxFile bytes, nothing installed" >&2
		return 1
	fi
	while IFS= read -r kfLine || [ -n "$kfLine" ]; do
		case $kfLine in
		*"PRIVATE KEY"* | PuTTY-User-Key-File*)
			echo "$1: holds a private key, nothing installed; keep only .pub lines on the card" >&2
			return 1
			;;
		esac
	done < "$1"
	kfFile=$1
	kfCr=$(printf '\r')
	kfBom=$(printf '\357\273\277')
	kfNo=0
	kfSeen=' '
	while IFS= read -r kfLine || [ -n "$kfLine" ]; do
		kfNo=$((kfNo + 1))
		kfLine=${kfLine%"$kfCr"}
		[ "$kfNo" -gt 1 ] || kfLine=${kfLine#"$kfBom"}
		set -f
		# shellcheck disable=SC2086 # first word only
		set -- $kfLine
		set +f
		case ${1:-#} in '#'*) continue ;; esac
		if ! kfKey=$(keysLine "$kfLine"); then
			echo "$kfFile: line $kfNo: not a public key, skipped" >&2
			continue
		fi
		kfBlob=${kfKey#* }
		kfBlob=${kfBlob%% *}
		case $kfSeen in *" $kfBlob "*) continue ;; esac
		kfSeen="$kfSeen$kfBlob "
		printf '%s\n' "$kfKey"
	done < "$kfFile"
	return 0
}

# keysAccount USER PASSWD: "uid gid home" of USER from the passwd(5) file
# PASSWD; status 1 when USER is not there.
keysAccount() {
	[ -r "$2" ] || return 1
	while IFS=: read -r kaName _ kaUid kaGid _ kaHome _; do
		if [ "$kaName" = "$1" ]; then
			printf '%s %s %s' "$kaUid" "$kaGid" "$kaHome"
			return 0
		fi
	done < "$2"
	return 1
}

# keysInstall KEYS HOME UID GID: adds the lines of KEYS (from keysFilter)
# whose key is not yet in HOME/.ssh/authorized_keys and prints how many.
# Lines already there stay as they are.  .ssh gets mode 0700, the file 0600,
# both owned by UID:GID.  The new file is written next to the old one and
# renamed over it.  A symbolic link, or anything else than a directory or a
# regular file, at HOME, .ssh or authorized_keys is refused (status 1), never
# followed.  No new key: nothing is made or changed.
keysInstall() {
	kiSsh=$2/.ssh
	kiDest=$kiSsh/authorized_keys
	if [ -L "$2" ] || [ ! -d "$2" ]; then
		echo "$2: no home directory, keys not installed" >&2
		return 1
	fi
	if [ -L "$kiSsh" ] || { [ -e "$kiSsh" ] && [ ! -d "$kiSsh" ]; }; then
		echo "$kiSsh: not a directory, keys not installed" >&2
		return 1
	fi
	if [ -L "$kiDest" ] || { [ -e "$kiDest" ] && [ ! -f "$kiDest" ]; }; then
		echo "$kiDest: not a regular file, keys not installed" >&2
		return 1
	fi
	kiNew=
	kiCount=0
	while IFS= read -r kiKey; do
		[ -n "$kiKey" ] || continue
		kiBlob=${kiKey#* }
		kiBlob=${kiBlob%% *}
		if [ -f "$kiDest" ]; then
			kiHave=
			while IFS= read -r kiOld || [ -n "$kiOld" ]; do
				case " $kiOld " in *" $kiBlob "*) kiHave=1 ;; esac
			done < "$kiDest"
			[ -z "$kiHave" ] || continue
		fi
		kiNew="$kiNew$kiKey
"
		kiCount=$((kiCount + 1))
	done <<KEYS
$1
KEYS
	if [ "$kiCount" -gt 0 ]; then
		[ -d "$kiSsh" ] || mkdir -m 700 "$kiSsh" || return 1
		chown "$3:$4" "$kiSsh" && chmod 700 "$kiSsh" || return 1
		kiTmp=$(umask 077 && mktemp "$kiSsh/.authorized_keys.XXXXXX") || return 1
		if ! {
			if [ -f "$kiDest" ]; then
				cat "$kiDest"
				[ -z "$(tail -c 1 "$kiDest")" ] || echo
			fi
			printf '%s' "$kiNew"
		} > "$kiTmp" || ! chown "$3:$4" "$kiTmp" || ! chmod 600 "$kiTmp" || ! mv -f "$kiTmp" "$kiDest"; then
			rm -f "$kiTmp"
			return 1
		fi
	fi
	echo "$kiCount"
}

# keysSetup FILE USER PASSWD: keysFilter, keysAccount and keysInstall in
# one; prints one line for the boot log.  A missing FILE, or one without a
# key (the template), changes nothing and prints nothing.
keysSetup() {
	[ -e "$1" ] || [ -L "$1" ] || return 0
	ksKeys=$(keysFilter "$1") || return 1
	[ -n "$ksKeys" ] || return 0
	if ! ksAccount=$(keysAccount "$2" "$3"); then
		echo "no user $2, keys not installed" >&2
		return 1
	fi
	read -r ksUid ksGid ksHome <<ACCOUNT
$ksAccount
ACCOUNT
	ksCount=$(keysInstall "$ksKeys" "$ksHome" "$ksUid" "$ksGid") || return 1
	echo "$ksCount key(s) from $1 added for $2"
}
