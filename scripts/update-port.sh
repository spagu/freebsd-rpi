#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Bump a port to a new tag or commit of its driver.  Run it in a checkout of
# the ports repository (spagu/freebsd-ports; or name it with -C) after
# tagging the driver: it rewrites DISTVERSION and GH_TAGNAME in
# <category>/<port>/Makefile and the distinfo (SHA-256 and SIZE of the GitHub
# archive the ports framework fetches), then prints what is left to do here:
# portsCommit of scripts/ports.conf and the driversRef of components.conf.
#
#   scripts/update-port.sh [-C checkout] -p category/port REF [VERSION]
#
# REF is a tag (v1.2.3) or a full commit id; VERSION is the port version
# of a commit (default 0.0.<today, UTC yyyymmdd>).  Needs fetch or curl.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"
. "$here/lib/pkgports.sh"

dir=.
port=
while getopts "C:p:" opt; do
	case $opt in
	C) dir=$OPTARG ;;
	p) port=$OPTARG ;;
	*) die "usage: $0 [-C checkout] -p category/port REF [VERSION]" ;;
	esac
done
shift $((OPTIND - 1))
[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: $0 [-C checkout] -p category/port REF [VERSION]"
ref=$1
case $ref in
v[0-9]*) version=${ref#v} ;;
*)
	echo "$ref" | grep -Eq '^[0-9a-f]{40}$' || die "REF must be a tag vX.Y.Z or a full commit id: $ref"
	version=${2:-0.0.$(date -u +%Y%m%d)}
	;;
esac

case $port in
*/*/* | /* | */ | "") die "name the port with -p category/port" ;;
*/*) ;;
*) die "name the port with -p category/port" ;;
esac
mk=$dir/$port/Makefile
[ -f "$mk" ] || die "no $mk"
project=$(sed -n 's/^GH_PROJECT=[[:space:]]*//p' "$mk")
account=$(sed -n 's/^GH_ACCOUNT=[[:space:]]*//p' "$mk")
[ -n "$project" ] && [ -n "$account" ] || die "$mk has no GH_ACCOUNT and GH_PROJECT"

# DISTVERSIONPREFIX is dropped below, so DISTVERSIONFULL is the version.
name=$(ghDistfile "$account" "$project" "$version" "$ref")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
url="https://codeload.github.com/$account/$project/tar.gz/$ref?dummy=/"
if command -v fetch > /dev/null 2>&1; then fetch -q -o "$tmp/$name" "$url"; else curl -fsSL -o "$tmp/$name" "$url"; fi ||
    die "download failed: $url"
printf 'TIMESTAMP = %s\nSHA256 (%s) = %s\nSIZE (%s) = %s\n' "$(date -u +%s)" \
    "$name" "$(sha256Of "$tmp/$name")" "$name" "$(wc -c < "$tmp/$name" | tr -d ' ')" > "$dir/$port/distinfo"
sed -e "s|^DISTVERSION=.*|DISTVERSION=	$version|" -e "s|^GH_TAGNAME=.*|GH_TAGNAME=	$ref|" \
    -e '/^DISTVERSIONPREFIX=/d' "$mk" > "$mk.new"
mv "$mk.new" "$mk"
say "$port: $ref, distinfo rewritten"
echo "ports.conf:      commit and push the ports repository, then portsCommit=<that commit>, portsSum from assemble-ports.sh -s"
echo "components.conf: driversRef=$ref driversSha256=$(sha256Of "$tmp/$name")   (if the project is driversRepo)"
