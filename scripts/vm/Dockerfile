# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Container that runs a FreeBSD arm64 VM under qemu (TCG, no KVM needed) so
# the image can be built from Linux or macOS.  Built by scripts/vm/vm.sh with
# the repository root as context; the VM disk lives outside, in /vm.
FROM debian:stable-slim

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        qemu-system-arm qemu-efi-aarch64 qemu-utils genisoimage \
        openssh-client curl ca-certificates xz-utils coreutils \
    && rm -rf /var/lib/apt/lists/*

# Same layout as the repository: vmctl.sh finds ../lib/common.sh.
COPY scripts/vm/*.sh /opt/freebsd-rpi/scripts/vm/
COPY scripts/lib/common.sh /opt/freebsd-rpi/scripts/lib/common.sh
ENTRYPOINT ["sh", "/opt/freebsd-rpi/scripts/vm/vmctl.sh"]
