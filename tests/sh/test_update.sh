#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/freebsd-rpi-update with stub pkg, kldstat, kldxref, sha256, id.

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

# run ARGS: runs the tool, sets status and output.
run() {
	: > "$LOG"
	output=$(sh "$REPO/files/freebsd-rpi-update" "$@" 2>&1) && status=0 || status=$?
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
finish
