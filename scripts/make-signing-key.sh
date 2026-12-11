#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Create the RSA key pair that signs the freebsd-rpi package repository.
# RSA 4096 from OpenSSL: the one key type every pkg(8) release verifies
# with signature_type "pubkey" (pkg-repo(8) also lists ecdsa and eddsa; they
# need a pkg new enough on every image, so they are not used).
#
#   scripts/make-signing-key.sh [-k PRIVATE] [-p PUBLIC]
#
# PRIVATE (default ~/.config/freebsd-rpi/pkg-signing.key) stays outside the
# repository, mode 0600; PUBLIC (default files/keys/freebsd-rpi.pub) is
# committed and shipped in the image.  Existing files are never overwritten.
# The private key goes into the secret PKG_SIGNING_KEY of the repository
# that builds the packages, spagu/freebsd-raspberry (docs/BUILD.md).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/lib/common.sh"

priv=${HOME:-.}/.config/freebsd-rpi/pkg-signing.key
pub=$here/../files/keys/freebsd-rpi.pub
while getopts k:p: opt; do
	case $opt in
	k) priv=$OPTARG ;;
	p) pub=$OPTARG ;;
	*) die "usage: $0 [-k PRIVATE] [-p PUBLIC]" ;;
	esac
done
need openssl
for f in "$priv" "$pub"; do
	[ ! -e "$f" ] || die "refusing to overwrite $f"
done
mkdir -p "$(dirname "$priv")" "$(dirname "$pub")"
(umask 077 && openssl genrsa -out "$priv" 4096 2> /dev/null) || die "key generation failed"
chmod 0600 "$priv"
openssl rsa -in "$priv" -pubout -out "$pub" 2> /dev/null || die "public key export failed"
say "private key: $priv (keep it secret; never commit it)"
say "public key:  $pub (commit it)"
