#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Runs as root inside the FreeBSD VM: the three build steps with the cache
# kept in /root/cache (it survives between runs, on the VM disk).
#
#   guest.sh RELEASE N
set -eu
[ $# -eq 2 ] || { echo "usage: $0 RELEASE N" >&2; exit 1; }
cd "$(dirname "$0")/../.."
export CACHE=/root/cache WORK=/root/work OUT=/root/out
make fetch RELEASE="$1"
make modules RELEASE="$1"
make image RELEASE="$1" BUILD="$2"
