#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/freebsd-rpi-update with stub pkg, kldstat, kldxref, sha256, id; the
# loader refresh (-b) with stub uname, df, sync, cp and mv on a faked FAT.

# Stubs are single-quoted sh bodies.
# shellcheck disable=SC2015,SC2016
NAME=update
. "$(dirname "$0")/lib.sh"
mktmp
BIN=$WORK/bin
MODS=$WORK/mods
LOG=$WORK/log
export LOG MODS
mkdir -p "$MODS"
echo old > "$MODS/if_bwfm.ko"
echo old > "$MODS/other.ko"
stub "$BIN" id 'echo ${FAKE_UID:-0}'
stub "$BIN" sha256 'sha256sum "$2" | cut -d " " -f 1'
stub "$BIN" kldstat 'printf "Id Refs Address Size Name\n1 1 0x1 0x1 kernel\n2 1 0x2 0x2 if_bwfm.ko\n3 1 0x3 0x3 nofile.ko\n"'
stub "$BIN" kldxref '[ "${FAIL:-}" = kldxref ] && exit 1; echo "kldxref $*" >> "$LOG"'
stub "$BIN" pkg 'echo "pkg $*" >> "$LOG"
case "$1" in
update) [ "${FAIL:-}" = update ] && exit 1 ;;
upgrade) [ "${FAIL:-}" = upgrade ] && exit 1
	[ "${CHANGE:-}" = loaded ] && echo new > "$MODS/if_bwfm.ko"
	[ "${CHANGE:-}" = unloaded ] && echo new > "$MODS/other.ko" ;;
query) echo "  freebsd-rpi-wifi-kmod 1.0" ;;
rquery) [ "${FAIL:-}" = rquery ] && exit 1; echo "  freebsd-rpi-wifi-kmod 1.1" ;;
esac
exit 0'
PATH=$BIN:$PATH
export RPI_MODDIR="$MODS"

# run ARGS: runs the tool, sets status and output.  "VAR=value run" sets VAR
# for one run only: some shells keep such an assignment after a function.
run() {
	: > "$LOG"
	output=$(sh "$REPO/files/freebsd-rpi-update" "$@" 2>&1) && status=0 || status=$?
	unset FAIL CHANGE FAKE_UID FAKE_ARCH UNMOUNTED FREE RPI_REPO RPI_PATTERN
}

run -x; expectEq "bad option: 2" 2 "$status"
run -n extra; expectEq "extra argument: 2" 2 "$status"

run -l
expectEq "list: 0" 0 "$status"
case $output in *"installed:"*"1.0"*"available:"*"1.1"*) check ok "list shows both" ;; *) check fail "list: $output" ;; esac
FAIL=update run -l; expectEq "list, repo unreadable: 1" 1 "$status"
FAIL=rquery run -l; expectEq "list, rquery fails: 1" 1 "$status"

run -n
expectEq "dry run: 0" 0 "$status"
expectIn "dry run uses pkg upgrade -n" "$LOG" "pkg upgrade -g -n -r freebsd-rpi freebsd-rpi-*-kmod"
grep -q kldxref "$LOG" && check fail "dry run ran kldxref" || check ok "dry run: no kldxref"
FAKE_UID=1000 run -n; expectEq "dry run as user: 0" 0 "$status"
FAKE_UID=1000 run; expectEq "not root: 1" 1 "$status"
case $output in *"run as root"*) check ok "not root message" ;; *) check fail "message: $output" ;; esac
FAIL=update run; expectEq "catalogue unreadable: 1" 1 "$status"

run
expectEq "nothing changed: 0" 0 "$status"
expectIn "upgrade restricted to the repository" "$LOG" "pkg upgrade -g -y -r freebsd-rpi freebsd-rpi-*-kmod"
expectIn "kldxref after upgrade" "$LOG" "kldxref $MODS"
CHANGE=unloaded run; expectEq "unloaded module changed: 0" 0 "$status"
CHANGE=loaded run
expectEq "loaded module changed: 3" 3 "$status"
case $output in *"  if_bwfm.ko"*) check ok "changed module named" ;; *) check fail "named: $output" ;; esac
FAIL=upgrade run; expectEq "upgrade fails: 1" 1 "$status"
FAIL=kldxref run; expectEq "kldxref fails: 1" 1 "$status"
RPI_REPO=other RPI_PATTERN='x-*' run -n
expectIn "repository and pattern from environment" "$LOG" "pkg upgrade -g -n -r other x-*"

# Loader refresh.  The stubs: df reports $FAT as a mount point with $FREE KiB
# free and anything else as part of /; cp spoils the new file with
# FAIL=compare and mv spoils the loader itself with FAIL=rename.
FAT=$WORK/efi
loaderNew=$WORK/loader.efi
export FAT
stub "$BIN" uname 'echo ${FAKE_ARCH:-aarch64}'
stub "$BIN" sync 'echo sync >> "$LOG"'
stub "$BIN" df 'm=/; [ "$2" = "$FAT" ] && [ -z "${UNMOUNTED:-}" ] && m=$FAT
echo "Filesystem 1024-blocks Used Avail Capacity Mounted on"
echo "/dev/msdosfs/EFI 51096 100 ${FREE:-40000} 1% $m"'
stub "$BIN" cp 'case "${FAIL:-} $2" in "compare "*.new) echo spoiled > "$2" ;; *) /bin/cp "$@" ;; esac'
stub "$BIN" mv 'case "${FAIL:-}" in rename) rm -f "$2"; echo spoiled > "$3" ;; *) /bin/mv "$@" ;; esac'
export RPI_EFI="$WORK/none $FAT" RPI_LOADER="$loaderNew"

# card NAME: a FAT partition with the old loader as NAME, the new one in /boot.
card() {
	rm -rf "$FAT"
	mkdir -p "$FAT/EFI/BOOT"
	onCard=$FAT/EFI/BOOT/$1
	echo "loader 1.1" > "$onCard"
	echo "loader 3.0" > "$loaderNew"
}
# unchanged DESCRIPTION: the card still starts the old loader, no temporary file.
unchanged() {
	expectEq "$1: status 1" 1 "$status"
	expectEq "$1: old loader in place" "loader 1.1" "$(cat "$onCard")"
	[ -e "${onCard%.efi}.new" ] && check fail "$1: temporary file left" || check ok "$1: no temporary file"
}

card bootaa64.efi
run -b -l; expectEq "loader and list together: 2" 2 "$status"
FAKE_UID=1000 run -b; unchanged "loader, not root"
UNMOUNTED=1 run -b; unchanged "FAT not mounted"
case $output in *"no FAT partition mounted"*) check ok "FAT not mounted: message" ;; *) check fail "message: $output" ;; esac
FREE=64 run -b; unchanged "FAT full"
case $output in *"64 KiB free"*) check ok "FAT full: message" ;; *) check fail "message: $output" ;; esac
[ -e "${onCard%.efi}.old" ] && check fail "FAT full: backup written" || check ok "FAT full: nothing written"
FAIL=compare run -b; unchanged "copy differs"
case $output in *"differs from"*) check ok "copy differs: message" ;; *) check fail "message: $output" ;; esac
FAIL=rename run -b; unchanged "loader differs after the rename"
FAKE_ARCH=riscv64 run -b; unchanged "unknown processor"
rm "$loaderNew"; run -b; unchanged "no /boot/loader.efi"
mv "$onCard" "$onCard.away"; echo "loader 3.0" > "$loaderNew"; run -b
expectEq "no loader on the FAT: 1" 1 "$status"
[ -e "$onCard" ] && check fail "loader created on a card without one" || check ok "no loader created"

card bootaa64.efi
rm -f "${onCard%.efi}.old"
FAKE_UID=1000 run -b -n
expectEq "loader dry run as user: 0" 0 "$status"
expectEq "loader dry run: nothing replaced" "loader 1.1" "$(cat "$onCard")"
[ -e "${onCard%.efi}.old" ] && check fail "dry run wrote a backup" || check ok "loader dry run: no backup"
case $output in *"would replace $onCard"*) check ok "loader dry run: message" ;; *) check fail "message: $output" ;; esac
echo stale > "${onCard%.efi}.new"
run -b
expectEq "loader refreshed: 0" 0 "$status"
expectEq "new loader on the FAT" "loader 3.0" "$(cat "$onCard")"
expectEq "old loader kept as backup" "loader 1.1" "$(cat "${onCard%.efi}.old")"
[ -e "${onCard%.efi}.new" ] && check fail "temporary file left" || check ok "temporary file gone"
expectIn "written out before the compare" "$LOG" sync
grep -q pkg "$LOG" && check fail "loader refresh ran pkg" || check ok "loader refresh: no pkg"
run -b
expectEq "loader current: 0" 0 "$status"
case $output in *"is current"*) check ok "loader current: message" ;; *) check fail "message: $output" ;; esac
expectEq "loader current: backup untouched" "loader 1.1" "$(cat "${onCard%.efi}.old")"
grep -q sync "$LOG" && check fail "current loader written again" || check ok "loader current: nothing written"

card bootarm.efi
FAKE_ARCH=armv7 run -b
expectEq "armv7 refreshed: 0" 0 "$status"
expectEq "armv7: bootarm.efi replaced" "loader 3.0" "$(cat "$onCard")"
finish
