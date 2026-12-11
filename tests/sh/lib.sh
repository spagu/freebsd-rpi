# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Shared helpers of the shell tests; sourced, never run.  A test file sets
# NAME, sources this file, then calls expect* and finally finish.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

REPO=$(cd "$(dirname "$0")/../.." && pwd)
fails=0

# check ok|fail description: print one result line.
check() {
	if [ "$1" = ok ]; then echo "ok   $NAME: $2"; else
		echo "FAIL $NAME: $2"
		fails=$((fails + 1))
	fi
}

# expectEq description expected actual
expectEq() {
	if [ "$2" = "$3" ]; then check ok "$1"; else
		check fail "$1"
		printf '       expected: %s\n       actual:   %s\n' "$2" "$3"
	fi
}

# expectIn description file fixed-text
expectIn() {
	if grep -qF -- "$3" "$2"; then check ok "$1"; else check fail "$1 (missing: $3)"; fi
}

# expectFile description path: the file exists.
expectFile() {
	if [ -e "$2" ]; then check ok "$1"; else check fail "$1 (no $2)"; fi
}

finish() {
	[ "$fails" -eq 0 ]
	exit $?
}

# mktmp: private work directory removed at exit; sets WORK.
mktmp() {
	WORK=$(mktemp -d)
	trap 'rm -rf "$WORK"' EXIT
}

# stub DIR NAME BODY: an executable NAME in DIR running the sh BODY.
stub() {
	mkdir -p "$1"
	printf '#!/bin/sh\n%s\n' "$3" > "$1/$2"
	chmod +x "$1/$2"
}
