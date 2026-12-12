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

# portsFixture: a copy of the scripts in $WORK/s with a small components.conf
# and ports.conf (writeConf SUM rewrites them), and the archive of a ports
# repository in $WORK/serve named by its commit c1 (sum sumA) that holds
# net/a-kmod (driver repoA at a tag) and audio/b-kmod (repoB at commit c2).
# Needs a "fetch" stub of the test.
portsFixture() {
	mkdir -p "$WORK/s/lib" "$WORK/serve" "$WORK/bin"
	cp "$REPO"/scripts/*.sh "$WORK/s/"
	cp "$REPO"/scripts/lib/*.sh "$WORK/s/lib/"
	c1=1111111111111111111111111111111111111111
	c2=2222222222222222222222222222222222222222
	# mkPort ORIGIN REPO TAG: the port ORIGIN of driver REPO in the tree.
	mkPort() {
		d=$WORK/src/overlay-$c1/$1
		mkdir -p "$d"
		printf 'PORTNAME=\t%s\nDISTVERSION=\t1.0.0\nGH_PROJECT=\t%s\nGH_TAGNAME=\t%s\n' "${1#*/}" "$2" "$3" > "$d/Makefile"
		printf 'SHA256 (spagu-%s-1.0.0-%s_GH0.tar.gz) = x\nSIZE (spagu-%s-1.0.0-%s_GH0.tar.gz) = 1\n' "$2" "$3" "$2" "$3" > "$d/distinfo"
		printf '/%%%%KMODDIR%%%%/%s.ko\n' "$2" > "$d/pkg-plist"
	}
	mkPort net/a-kmod repoA v1.0.0
	mkPort audio/b-kmod repoB $c2
	echo readme > "$WORK/src/overlay-$c1/README.md"
	tar -czf "$WORK/serve/$c1" -C "$WORK/src" "overlay-$c1"
	sumA=$(sha256Of "$WORK/serve/$c1")
	# writeConf SUM: components.conf and ports.conf of the fixture.
	writeConf() {
		printf 'driverOwner=spagu\ndriverRepos="\nrepoA v1.0.0 - module\nrepoB %s - module\n"\ndriverSkip="skipme"\n' \
		    "$c2" > "$WORK/s/components.conf"
		printf 'portsRepo=overlay\nportsCommit=%s\nportsSum=%s\nports="\nnet/a-kmod repoA aarch64\naudio/b-kmod repoB amd64\n"\nportsPending=""\n' \
		    "$c1" "$1" > "$WORK/s/ports.conf"
		printf 'portsGitUrl=https://example.invalid/ports.git\nportsBranch=2099Q1\n' >> "$WORK/s/ports.conf"
	}
	writeConf "$sumA"
}
