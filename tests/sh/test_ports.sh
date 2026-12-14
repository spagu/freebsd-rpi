#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The list of ports, assemble-ports.sh, check-ports.sh and
# update-port.sh with stub fetch: no network.

# shellcheck disable=SC2015,SC2016
NAME=ports
. "$(dirname "$0")/lib.sh"
mktmp
S=$REPO/scripts

# The real list: the overlay commit is a full id, arches known, every driver repository
# has a port, the driver folders of the ports match driverDirs.
# shellcheck source=../../scripts/components.conf
. "$S/components.conf"
# shellcheck source=../../scripts/ports.conf
. "$S/ports.conf"
# shellcheck source=../../scripts/lib/common.sh
. "$S/lib/common.sh"
# shellcheck source=../../scripts/lib/pkgports.sh
. "$S/lib/pkgports.sh"
expectEq "the overlay commit is 40 hex" 1 "$(echo "$portsCommit" | grep -Ec '^[0-9a-f]{40}$')"
expectEq "the overlay sum is 64 hex" 1 "$(echo "$portsSum" | grep -Ec '^[0-9a-f]{64}$')"
expectEq "origins are category/port" 0 "$(portRows "" | awk '$1 !~ /^[a-z]+\/[A-Za-z0-9_-]+$/' | wc -l | tr -d ' ')"
expectEq "arches are aarch64 or amd64" 0 "$(portRows "" | awk '$3 != "aarch64" && $3 != "amd64"' | wc -l | tr -d ' ')"
echo "$driverDirs" | while read -r r _; do
	[ -n "$r" ] || continue
	[ -n "$(portRows aarch64 | awk -v r="$r" '$2 == r')" ] || echo "no port: $r"
done > "$WORK/missing"
expectEq "every driver has a port" 0 "$(wc -l < "$WORK/missing" | tr -d ' ')"
expectEq "laptop ports are amd64" 3 "$(portRows amd64 | wc -l | tr -d ' ')"
# driverReposNot: every entry names a supported release and a driver.
. "$REPO/scripts/lib/release.sh"
for pair in $driverReposNot; do
	case " $supportedReleases " in *" ${pair%%:*} "*) check ok "driverReposNot $pair: release" ;; *) check fail "driverReposNot $pair: release" ;; esac
	echo "$driverDirs" | awk -v r="${pair#*:}" '$1 == r { f = 1 } END { exit !f }' &&
	    check ok "driverReposNot $pair: driver" || check fail "driverReposNot $pair: driver"
done
expectEq "driversRef is no branch name" 0 "$(echo "$driversRef" | grep -Ec '^(main|master)$')"
expectEq "driversSha256 is 64 hex" 1 "$(echo "$driversSha256" | grep -Ec '^[0-9a-f]{64}$')"
expectEq "every driver folder has a make target" 0 "$(echo "$driverDirs" | awk 'NF && NF != 2' | wc -l | tr -d ' ')"

portsFixture
stub "$WORK/bin" fetch 'cp "$WORK/serve/$(basename "$4")" "$3"'
export WORK
run() { out=$(PATH=$WORK/bin:$PATH CACHE=$WORK/cache sh "$@" 2>&1) && status=0 || status=$?; }

# assemble-ports.sh
run "$WORK/s/assemble-ports.sh" "$WORK/ov"
expectEq "assemble runs" 0 "$status"
expectFile "port placed under its category" "$WORK/ov/net/a-kmod/Makefile"
expectFile "second port, other category" "$WORK/ov/audio/b-kmod/distinfo"
[ -e "$WORK/ov/README.md" ] && check fail "files outside the ports copied" || check ok "only the listed ports are copied"
expectEq "one archive fetched for all ports" 1 "$(find "$WORK/cache/ports-src" -name '*.tar.gz' | wc -l | tr -d ' ')"
run "$WORK/s/assemble-ports.sh" -s
expectEq "sums mode prints the portsSum line" "portsSum=$sumA" "$(echo "$out" | grep '^portsSum')"
writeConf "0000000000000000000000000000000000000000000000000000000000000000"
rm -rf "$WORK/cache"
run "$WORK/s/assemble-ports.sh" "$WORK/ov2"
expectEq "wrong checksum stops" 1 "$status"
case $out in *"checksum mismatch"*) check ok "checksum message" ;; *) check fail "message: $out" ;; esac
writeConf -
run "$WORK/s/assemble-ports.sh" "$WORK/ov3"
case $out in *"unpinned"*) check ok "unpinned entry warns" ;; *) check fail "no warning: $out" ;; esac
PATH=$WORK/bin:$PATH CACHE=$WORK/cache RELEASE_BUILD=1 sh "$WORK/s/assemble-ports.sh" "$WORK/ov4" > /dev/null 2>&1 && check fail "RELEASE_BUILD with -" || check ok "RELEASE_BUILD stops on an unpinned entry"
writeConf "$sumA"
sed -i.bak 's|net/a-kmod|net/nope|' "$WORK/s/ports.conf"
rm -rf "$WORK/cache"
run "$WORK/s/assemble-ports.sh" "$WORK/ov5"
expectEq "missing port directory stops" 1 "$status"
case $out in *"no port net/nope"*) check ok "missing port message" ;; *) check fail "message: $out" ;; esac
run "$WORK/s/assemble-ports.sh"
expectEq "no argument" 1 "$status"

# check-ports.sh
writeConf "$sumA"
run "$WORK/s/check-ports.sh" "$WORK/ov"
expectEq "consistent overlay passes" 0 "$status"
sed -i.bak 's|^GH_TAGNAME=.*|GH_TAGNAME=\tv0.9.0|' "$WORK/ov/net/a-kmod/Makefile"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"GH_TAGNAME is 'v0.9.0'"*) check ok "tag mismatch found" ;; *) check fail "tag: $out" ;; esac
case $out in *"distinfo has no SHA256"*) check ok "distinfo without the archive found" ;; *) check fail "distinfo: $out" ;; esac
printf 'GH_TAGNAME=\tv1.0.0\n' >> "$WORK/ov/net/a-kmod/Makefile"
sed -i.bak 's|^GH_TAGNAME=\tv0.9.0||' "$WORK/ov/net/a-kmod/Makefile"
sed -i.bak -e 's|^GH_PROJECT=.*|GH_PROJECT=\tother|' -e 's|^WRKSRC_SUBDIR=.*|WRKSRC_SUBDIR=\tdrivers/x|' "$WORK/ov/net/a-kmod/Makefile"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"GH_PROJECT is 'other'"*) check ok "project mismatch found" ;; *) check fail "project: $out" ;; esac
case $out in *"WRKSRC_SUBDIR is 'drivers/x', expected 'drivers/a'"*) check ok "subdirectory mismatch found" ;; *) check fail "subdir: $out" ;; esac
sed -i.bak -e 's|^GH_PROJECT=.*|GH_PROJECT=\tmono|' -e 's|^WRKSRC_SUBDIR=.*|WRKSRC_SUBDIR=\tdrivers/a|' "$WORK/ov/net/a-kmod/Makefile"
echo '/%%KMODDIR%%/skipme.ko' >> "$WORK/ov/net/a-kmod/pkg-plist"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"skipped module skipme"*) check ok "skipped module in plist found" ;; *) check fail "skip: $out" ;; esac
rm -rf "$WORK/ov/audio"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"b: no port"*) check ok "missing port found" ;; *) check fail "missing: $out" ;; esac
run "$WORK/s/check-ports.sh"
expectEq "check-ports needs the overlay" 1 "$status"

# update-port.sh in a fake checkout of the ports repository.
mkdir -p "$WORK/drv/net/p1"
printf 'PORTNAME=\tp1\nDISTVERSIONPREFIX=\tv\nDISTVERSION=\t1.0.0\nUSE_GITHUB=\tyes\nGH_ACCOUNT=\tspagu\nGH_PROJECT=\tdrv\nGH_TAGNAME=\tv1.0.0\n' > "$WORK/drv/net/p1/Makefile"
mkdir -p "$WORK/src/drv-v1.1.0"
echo content > "$WORK/src/drv-v1.1.0/f"
tar -czf "$WORK/serve/v1.1.0" -C "$WORK/src" drv-v1.1.0
cp "$WORK/serve/v1.1.0" "$WORK/serve/$c1"
stub "$WORK/bin" fetch 'u=${4##*/tar.gz/}; cp "$WORK/serve/${u%%\?*}" "$3"'
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 v1.1.0
expectEq "update-port runs" 0 "$status"
mk=$WORK/drv/net/p1/Makefile
expectIn "version rewritten" "$mk" "DISTVERSION=	1.1.0"
expectIn "tag rewritten" "$mk" "GH_TAGNAME=	v1.1.0"
grep -q DISTVERSIONPREFIX "$mk" && check fail "DISTVERSIONPREFIX kept" || check ok "DISTVERSIONPREFIX dropped"
want=$(sha256Of "$WORK/serve/v1.1.0")
expectIn "distinfo sha256 (name with version and tag, as bsd.sites.mk)" "$WORK/drv/net/p1/distinfo" "SHA256 (spagu-drv-1.1.0-v1.1.0_GH0.tar.gz) = $want"
expectIn "distinfo size" "$WORK/drv/net/p1/distinfo" "SIZE (spagu-drv-1.1.0-v1.1.0_GH0.tar.gz) = $(wc -c < "$WORK/serve/v1.1.0" | tr -d ' ')"
case $out in *"ports.conf:"*"portsCommit="*) check ok "says what to change in ports.conf" ;; *) check fail "no line: $out" ;; esac
case $out in *"components.conf: driversRef=v1.1.0 driversSha256=$want"*) check ok "prints the components.conf sum" ;; *) check fail "no sum: $out" ;; esac
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 $c1 0.2.0
expectIn "commit with an explicit version" "$mk" "DISTVERSION=	0.2.0"
expectIn "commit as tag name" "$mk" "GH_TAGNAME=	$c1"
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 $c1
expectIn "commit with the date version" "$mk" "DISTVERSION=	0.0.$(date -u +%Y%m%d)"
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 main
expectEq "a branch name is refused" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv" v1.1.0
expectEq "the port must be named" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv" -p p1 v1.1.0
expectEq "a port without its category is refused" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv" -p net/nope v1.1.0
expectEq "unknown port" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 v9.9.9
expectEq "failed download stops" 1 "$status"
run "$S/update-port.sh"
expectEq "no argument" 1 "$status"
run "$S/update-port.sh" -z v1
expectEq "bad option" 1 "$status"
printf 'PORTNAME=\tp\n' > "$WORK/drv/net/p1/Makefile"
run "$S/update-port.sh" -C "$WORK/drv" -p net/p1 v1.1.0
expectEq "a Makefile without GH_PROJECT" 1 "$status"

# ghDistfile and portDistfile: the names of Mk/bsd.sites.mk.
# shellcheck source=../../scripts/lib/common.sh
. "$S/lib/common.sh"
# shellcheck source=../../scripts/lib/pkgports.sh
. "$S/lib/pkgports.sh"
expectEq "tag equal to DISTVERSIONFULL" "spagu-drv-v1.0.0_GH0.tar.gz" "$(ghDistfile spagu drv v1.0.0 v1.0.0)"
expectEq "tag with v and bare version" "spagu-drv-1.0.0-v1.0.0_GH0.tar.gz" "$(ghDistfile spagu drv 1.0.0 v1.0.0)"
expectEq "commit id" "spagu-drv-0.1-$c1""_GH0.tar.gz" "$(ghDistfile spagu drv 0.1 "$c1")"
expectEq "slash in the tag" "spagu-drv-1.0-rel-1.0_GH0.tar.gz" "$(ghDistfile spagu drv 1.0 rel/1.0)"
mkdir -p "$WORK/pd"
printf 'DISTVERSIONPREFIX=\tv\nDISTVERSION=\t2.0\nGH_ACCOUNT=\tother\nGH_PROJECT=\tx\nGH_TAGNAME=\tv2.0\n' > "$WORK/pd/Makefile"
expectEq "portDistfile with prefix and account" "other-x-v2.0_GH0.tar.gz" "$(portDistfile "$WORK/pd")"
printf 'DISTVERSION=\t2.0\nDISTVERSIONSUFFIX=\t-b\nGH_PROJECT=\tx\nGH_TAGNAME=\tv2.0\n' > "$WORK/pd/Makefile"
expectEq "portDistfile default account, suffix" "spagu-x-2.0-b-v2.0_GH0.tar.gz" "$(portDistfile "$WORK/pd")"
printf 'DISTVERSIONPREFIX=\tv\nDISTVERSION=\t0.69.3\nGH_PROJECT=\tx\n' > "$WORK/pd/Makefile"
expectEq "portDistfile without GH_TAGNAME: the version is the tag" "spagu-x-v0.69.3_GH0.tar.gz" "$(portDistfile "$WORK/pd")"
finish
