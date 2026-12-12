#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# The ports reference list, assemble-ports.sh, check-ports.sh and
# update-port.sh with stub fetch: no network.

# shellcheck disable=SC2015,SC2016
NAME=ports
. "$(dirname "$0")/lib.sh"
mktmp
S=$REPO/scripts

# The real list: commits are full ids, arches known, every driver repository
# has a port or is named in portsPending, GitHub names match driverRepos.
# shellcheck source=../../scripts/components.conf
. "$S/components.conf"
# shellcheck source=../../scripts/ports.conf
. "$S/ports.conf"
# shellcheck source=../../scripts/lib/common.sh
. "$S/lib/common.sh"
# shellcheck source=../../scripts/lib/pkgports.sh
. "$S/lib/pkgports.sh"
expectEq "all commits are 40 hex" 0 "$(portRows "" | awk '$2 !~ /^[0-9a-f]{40}$/' | wc -l | tr -d ' ')"
expectEq "arches are aarch64 or amd64" 0 "$(portRows "" | awk '$5 != "aarch64" && $5 != "amd64"' | wc -l | tr -d ' ')"
echo "$driverRepos" | while read -r r _; do
	[ -n "$r" ] || continue
	case " $portsPending " in *" $r "*) continue ;; esac
	[ -n "$(portRows aarch64 | awk -v r="$r" '$1 == r')" ] || echo "no port: $r"
done > "$WORK/missing"
expectEq "every driver repository has a port or is pending" 0 "$(wc -l < "$WORK/missing" | tr -d ' ')"
expectEq "laptop ports are amd64" 3 "$(portRows amd64 | wc -l | tr -d ' ')"
expectEq "driverRepos pins no branch name" 0 "$(echo "$driverRepos" | awk 'NF && $2 == "main"' | wc -l | tr -d ' ')"

portsFixture
stub "$WORK/bin" fetch 'cp "$WORK/serve/$(basename "$4")" "$3"'
export WORK
run() { out=$(PATH=$WORK/bin:$PATH CACHE=$WORK/cache sh "$@" 2>&1) && status=0 || status=$?; }

# assemble-ports.sh
run "$WORK/s/assemble-ports.sh" "$WORK/ov"
expectEq "assemble runs" 0 "$status"
expectFile "port placed under its category" "$WORK/ov/net/a-kmod/Makefile"
expectFile "second port, other category" "$WORK/ov/audio/b-kmod/distinfo"
run "$WORK/s/assemble-ports.sh" -s
expectEq "sums mode prints the sha256 of the archive" "repoA $c1 ports/a-kmod net aarch64 $sumA" "$(echo "$out" | grep '^repoA')"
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
sed -i.bak 's|ports/a-kmod|ports/nope|' "$WORK/s/ports.conf"
rm -rf "$WORK/cache"
run "$WORK/s/assemble-ports.sh" "$WORK/ov5"
expectEq "missing port directory stops" 1 "$status"
case $out in *"no port at ports/nope"*) check ok "missing port message" ;; *) check fail "message: $out" ;; esac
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
echo '/%%KMODDIR%%/skipme.ko' >> "$WORK/ov/net/a-kmod/pkg-plist"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"skipped module skipme"*) check ok "skipped module in plist found" ;; *) check fail "skip: $out" ;; esac
rm -rf "$WORK/ov/audio"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"repoB: no port"*) check ok "missing port found" ;; *) check fail "missing: $out" ;; esac
echo 'portsPending="repoB"' >> "$WORK/s/ports.conf"
run "$WORK/s/check-ports.sh" "$WORK/ov"
case $out in *"repoB"*) check fail "pending repository checked: $out" ;; *) check ok "portsPending skipped" ;; esac
run "$WORK/s/check-ports.sh"
expectEq "check-ports needs the overlay" 1 "$status"

# update-port.sh in a fake driver repository.
mkdir -p "$WORK/drv/ports/p1" "$WORK/drv2/ports/p1" "$WORK/drv2/ports/p2"
printf 'PORTNAME=\tp1\nDISTVERSIONPREFIX=\tv\nDISTVERSION=\t1.0.0\nUSE_GITHUB=\tyes\nGH_ACCOUNT=\tspagu\nGH_PROJECT=\tdrv\nGH_TAGNAME=\tv1.0.0\n' > "$WORK/drv/ports/p1/Makefile"
cp "$WORK/drv/ports/p1/Makefile" "$WORK/drv2/ports/p1/"
cp "$WORK/drv/ports/p1/Makefile" "$WORK/drv2/ports/p2/"
mkdir -p "$WORK/src/drv-v1.1.0"
echo content > "$WORK/src/drv-v1.1.0/f"
tar -czf "$WORK/serve/v1.1.0" -C "$WORK/src" drv-v1.1.0
cp "$WORK/serve/v1.1.0" "$WORK/serve/$c1"
stub "$WORK/bin" fetch 'u=${4##*/tar.gz/}; cp "$WORK/serve/${u%%\?*}" "$3"'
run "$S/update-port.sh" -C "$WORK/drv" v1.1.0
expectEq "update-port runs" 0 "$status"
mk=$WORK/drv/ports/p1/Makefile
expectIn "version rewritten" "$mk" "DISTVERSION=	1.1.0"
expectIn "tag rewritten" "$mk" "GH_TAGNAME=	v1.1.0"
grep -q DISTVERSIONPREFIX "$mk" && check fail "DISTVERSIONPREFIX kept" || check ok "DISTVERSIONPREFIX dropped"
want=$(sha256Of "$WORK/serve/v1.1.0")
expectIn "distinfo sha256 (name with version and tag, as bsd.sites.mk)" "$WORK/drv/ports/p1/distinfo" "SHA256 (spagu-drv-1.1.0-v1.1.0_GH0.tar.gz) = $want"
expectIn "distinfo size" "$WORK/drv/ports/p1/distinfo" "SIZE (spagu-drv-1.1.0-v1.1.0_GH0.tar.gz) = $(wc -c < "$WORK/serve/v1.1.0" | tr -d ' ')"
case $out in *"ports.conf:"*"ports/p1"*) check ok "prints the ports.conf line" ;; *) check fail "no line: $out" ;; esac
case $out in *"components.conf: drv v1.1.0 $want"*) check ok "prints the components.conf sum" ;; *) check fail "no sum: $out" ;; esac
run "$S/update-port.sh" -C "$WORK/drv" $c1 0.2.0
expectIn "commit with an explicit version" "$mk" "DISTVERSION=	0.2.0"
expectIn "commit as tag name" "$mk" "GH_TAGNAME=	$c1"
run "$S/update-port.sh" -C "$WORK/drv" $c1
expectIn "commit with the date version" "$mk" "DISTVERSION=	0.0.$(date -u +%Y%m%d)"
run "$S/update-port.sh" -C "$WORK/drv" main
expectEq "a branch name is refused" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv2" v1.1.0
expectEq "several ports need -p" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv2" -p p2 v1.1.0
expectEq "-p names the port" 0 "$status"
run "$S/update-port.sh" -C "$WORK/drv2" -p nope v1.1.0
expectEq "unknown port" 1 "$status"
run "$S/update-port.sh" -C "$WORK/drv" v9.9.9
expectEq "failed download stops" 1 "$status"
run "$S/update-port.sh"
expectEq "no argument" 1 "$status"
run "$S/update-port.sh" -z v1
expectEq "bad option" 1 "$status"
printf 'PORTNAME=\tp\n' > "$WORK/drv/ports/p1/Makefile"
run "$S/update-port.sh" -C "$WORK/drv" v1.1.0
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
