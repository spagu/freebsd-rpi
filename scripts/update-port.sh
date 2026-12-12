#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Bump a driver's port to a new tag or commit.  Run it in the driver
# repository (or name it with -C) after tagging: it rewrites DISTVERSION and
# GH_TAGNAME in ports/<port>/Makefile and the distinfo (SHA-256 and SIZE of
# the GitHub archive the ports framework fetches), then prints the line for
# scripts/ports.conf (the commit of the port bump is still to be made: use
# its id) and the driverRepos ref.
#
#   scripts/update-port.sh [-C repo] [-p port] REF [VERSION]
#
# REF is a tag (v1.2.3) or a full commit id; VERSION is the port version
# of a commit (default 0.0.<today, UTC yyyymmdd>).  -p names the port directory
# below ports/ (default: the only one).  Needs fetch or curl.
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
	*) die "usage: $0 [-C repo] [-p port] REF [VERSION]" ;;
	esac
done
shift $((OPTIND - 1))
[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: $0 [-C repo] [-p port] REF [VERSION]"
ref=$1
case $ref in
v[0-9]*) version=${ref#v} ;;
*)
	echo "$ref" | grep -Eq '^[0-9a-f]{40}$' || die "REF must be a tag vX.Y.Z or a full commit id: $ref"
	version=${2:-0.0.$(date -u +%Y%m%d)}
	;;
esac

# Which port: -p, else the only directory below ports/.
if [ -z "$port" ]; then
	set -- "$dir"/ports/*/
	[ $# -eq 1 ] && [ -d "$1" ] || die "several ports in $dir/ports: name one with -p"
	port=$(basename "$1")
fi
mk=$dir/ports/$port/Makefile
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
    "$name" "$(sha256Of "$tmp/$name")" "$name" "$(wc -c < "$tmp/$name" | tr -d ' ')" > "$dir/ports/$port/distinfo"
sed -e "s|^DISTVERSION=.*|DISTVERSION=	$version|" -e "s|^GH_TAGNAME=.*|GH_TAGNAME=	$ref|" \
    -e '/^DISTVERSIONPREFIX=/d' "$mk" > "$mk.new"
mv "$mk.new" "$mk"
say "$port: $ref, distinfo rewritten"
echo "ports.conf:     $project <commit of the port bump> ports/$port <category> <arch> -"
echo "components.conf: $project $ref $(sha256Of "$tmp/$name") <make targets>   (driverRepos, if the project is one)"
