#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/rpi_boards.sh and files/rc.d/rpi_modules with stub sysctl, kenv and
# kldload, for every board.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=rpi_modules
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/files/rpi_boards.sh"
BIN=$WORK/bin
PATH=$BIN:$PATH
LOG=$WORK/kld.log
export LOG

# setBoard FDT SMBIOS: sysctl answers FDT (fails when empty), kenv SMBIOS.
setBoard() {
	stub "$BIN" sysctl "[ -n '$1' ] || exit 1; echo '$1'"
	stub "$BIN" kenv "[ -n '$2' ] || exit 1; echo '$2'"
}
# kldload stub: logs the call, fails for the module named in FAIL.
stub "$BIN" kldload 'echo "$*" >> "$LOG"; [ "$2" != "$FAIL" ]'
FAIL=
export FAIL

# boardModel: device tree first, SMBIOS second, empty when neither.
setBoard "Raspberry Pi 4 Model B Rev 1.5" "ignored"
expectEq "model from the device tree" "Raspberry Pi 4 Model B Rev 1.5" "$(boardModel)"
setBoard "" "Raspberry Pi 5 Model B Rev 1.0"
expectEq "model from SMBIOS" "Raspberry Pi 5 Model B Rev 1.0" "$(boardModel)"
setBoard "" ""
expectEq "no model" "" "$(boardModel)"

# boardId and boardModules for every board.
checkBoard() { # model id modules
	expectEq "$2 id" "$2" "$(boardId "$1")"
	expectEq "$2 modules" "$3" "$(boardModules "$2")"
}
sound="vchiq bcm2835_audio"
checkBoard "Raspberry Pi 5 Model B Rev 1.0" pi5 "cywfm rpi5bt rp1 rp1eth rp1gpio rp1iic rp1pwm rp1spi rp1uart rp1fan rpitemp rpifreq rpiwdog rpirng rpigio"
checkBoard "Raspberry Pi 4 Model B Rev 1.5" pi4 "cywfm ng_h4 $sound rpitemp rpipower"
checkBoard "Raspberry Pi 400 Rev 1.0" pi400 "cywfm ng_h4 $sound rpitemp rpipower"
checkBoard "Raspberry Pi Zero 2 W Rev 1.0" zero2w "cywfm ng_h4 rpitemp rpipower"
checkBoard "Raspberry Pi 3 Model B Rev 1.2" pi3 "cywfm ng_h4 $sound rpitemp rpipower"
checkBoard "Raspberry Pi 2 Model B Rev 1.2" pi2 "$sound rpitemp rpipower"
expectEq "Pi 2 v1.2 as the device tree file spells it" pi2 "$(boardId "Raspberry Pi 2 Model B rev 1.2")"
boardId "Raspberry Pi 2 Model B" > /dev/null && check fail "Pi 2 without a revision rejected" || check ok "Pi 2 without a revision rejected"
boardId "Raspberry Pi 2 Model B Rev 1.1" > /dev/null && check fail "Pi 2 v1.1 (32-bit) rejected" || check ok "Pi 2 v1.1 (32-bit) rejected"
boardId "Some Other Board" > /dev/null && check fail "unknown model rejected" || check ok "unknown model rejected"
boardId "" > /dev/null && check fail "empty model rejected" || check ok "empty model rejected"
boardModules nope > /dev/null && check fail "unknown id has no modules" || check ok "unknown id has no modules"

# modulesAdjust: add, skip, no duplicates, no change.
expectEq "adjust adds" "a b c" "$(modulesAdjust "a b" "c" "")"
expectEq "adjust skips" "a c" "$(modulesAdjust "a b c" "" "b")"
expectEq "adjust drops duplicates" "a b" "$(modulesAdjust "a b" "a" "")"
expectEq "skip wins over add" "a" "$(modulesAdjust "a" "b" "b")"
expectEq "adjust keeps the list" "a b" "$(modulesAdjust "a b" "" "")"

# modulesLoad: report, failures.
: > "$LOG"
out=$(modulesLoad "m1 m2")
expectEq "loaded report" "rpi_modules: loaded: m1 m2" "$out"
expectEq "kldload -n per module" "-n m1
-n m2" "$(cat "$LOG")"
out=$(FAIL=m2 modulesLoad "m1 m2" 2>&1) && rc=0 || rc=$?
expectEq "failure reported" "rpi_modules: loaded: m1
rpi_modules: not loaded: m2" "$out"
expectEq "failure status" 1 "$rc"
out=$(FAIL=m1 modulesLoad "m1" 2>&1) || true
expectEq "nothing loaded" "rpi_modules: not loaded: m1" "$out"

# modulesRun: every board end to end, knobs, unknown board.
run() { setBoard "$1" "$2"; : > "$LOG"; modulesRun "$3" "$4" 2>&1; }
# has DESCRIPTION TEXT NEEDLE: TEXT contains NEEDLE.
has() {
	printf '%s\n' "$2" > "$WORK/has.txt"
	expectIn "$1" "$WORK/has.txt" "$3"
}
out=$(run "" "Raspberry Pi 5 Model B Rev 1.0" "" "")
has "Pi 5 announced" "$out" "rpi_modules: pi5 (Raspberry Pi 5 Model B Rev 1.0)"
expectEq "Pi 5 first module cywfm" "-n cywfm" "$(head -n 1 "$LOG")"
expectEq "Pi 5 loads 15 modules" 15 "$(wc -l < "$LOG" | tr -d ' ')"
run "Raspberry Pi 4 Model B Rev 1.5" "" "rp1peek" "rpitemp" > /dev/null
expectEq "Pi 4 knobs: add rp1peek, skip rpitemp" "-n cywfm -n ng_h4 -n vchiq -n bcm2835_audio -n rpipower -n rp1peek" "$(tr '\n' ' ' < "$LOG" | sed 's/ $//')"
run "Raspberry Pi Zero 2 W Rev 1.0" "" "" "" > /dev/null
expectEq "Zero 2 W loads 4 modules" 4 "$(wc -l < "$LOG" | tr -d ' ')"
run "Raspberry Pi 3 Model B Rev 1.2" "" "" "" > /dev/null
expectEq "Pi 3 B loads 6 modules" 6 "$(wc -l < "$LOG" | tr -d ' ')"
out=$(run "Raspberry Pi 2 Model B Rev 1.2" "" "" "")
expectEq "Pi 2 v1.2 loads 4 modules, no Wi-Fi or Bluetooth" "-n vchiq -n bcm2835_audio -n rpitemp -n rpipower" "$(tr '\n' ' ' < "$LOG" | sed 's/ $//')"
has "Pi 2 v1.2 announced as experimental" "$out" "rpi_modules: pi2 (Raspberry Pi 2 Model B Rev 1.2), experimental: not yet booted by the authors"
out=$(run "Raspberry Pi 4 Model B Rev 1.5" "" "" "")
case $out in *experimental*) check fail "Pi 4 marked experimental" ;; *) check ok "a tested board is not marked experimental" ;; esac
run "Raspberry Pi 400 Rev 1.0" "" "" "" > /dev/null
expectEq "Pi 400 loads 6 modules" 6 "$(wc -l < "$LOG" | tr -d ' ')"
out=$(run "Vendor Board" "" "" "")
expectEq "unknown board" "rpi_modules: board 'Vendor Board' not recognised, no modules loaded" "$out"
expectEq "unknown board loads nothing" "" "$(cat "$LOG")"
out=$(run "" "" "" "")
expectEq "no model at all" "rpi_modules: board 'unknown' not recognised, no modules loaded" "$out"

# rc script: a fake rc.subr runs start_cmd; paths point into WORK.
mkdir -p "$WORK/share"
cp "$REPO/files/rpi_boards.sh" "$WORK/share/boards.sh"
printf '%s\n' 'load_rc_config() { rpi_modules_add=${ADD-}; rpi_modules_skip=${SKIP-}; }' \
    'run_rc_command() { if [ "$1" = stop ]; then eval "$stop_cmd"; else eval "$start_cmd"; fi; }' > "$WORK/rc.subr"
sed -e "s#/etc/rc.subr#$WORK/rc.subr#" \
    -e "s#/usr/local/share/freebsd-rpi/boards.sh#$WORK/share/boards.sh#" \
    "$REPO/files/rc.d/rpi_modules" > "$WORK/rpi_modules"
setBoard "Raspberry Pi Zero 2 W Rev 1.0" ""
: > "$LOG"
out=$(ADD=extra SKIP=rpipower sh "$WORK/rpi_modules" start 2>&1)
has "rc start announces the board" "$out" "rpi_modules: zero2w"
expectEq "rc start honours the knobs" "-n cywfm -n ng_h4 -n rpitemp -n extra" "$(tr '\n' ' ' < "$LOG" | sed 's/ $//')"
sh "$WORK/rpi_modules" stop && check ok "rc stop does nothing" || check fail "rc stop"
expectIn "rc script provides rpi_modules" "$REPO/files/rc.d/rpi_modules" "# PROVIDE: rpi_modules"
expectIn "rc script runs before netif and bluetooth" "$REPO/files/rc.d/rpi_modules" "# BEFORE: netif bluetooth"
finish
