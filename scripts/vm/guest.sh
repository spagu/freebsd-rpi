#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Runs as root inside the FreeBSD VM: the three build steps with the cache
# kept in /root/cache (it survives between runs, on the VM disk).
#
#   guest.sh RELEASE N [lite]     lite: the lite image instead of the full one
set -eu
[ $# -ge 2 ] && [ $# -le 3 ] || { echo "usage: $0 RELEASE N [lite]" >&2; exit 1; }
case ${3:-full} in full) target=image ;; lite) target=image-lite ;; *) echo "usage: $0 RELEASE N [lite]" >&2; exit 1 ;; esac
cd "$(dirname "$0")/../.."
export CACHE=/root/cache WORK=/root/work OUT=/root/out
make fetch RELEASE="$1"
make modules RELEASE="$1"
make "$target" RELEASE="$1" BUILD="$2"
