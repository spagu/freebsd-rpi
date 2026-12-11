#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Run every tests/sh/test_*.sh; non-zero when any test fails.
#   sh tests/run.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
status=0
for t in "$here"/sh/test_*.sh; do
	sh "$t" || status=1
done
exit $status
