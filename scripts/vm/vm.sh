#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Host side of the VM build.  On Linux it builds the container of
# scripts/vm/Dockerfile and runs vmctl.sh in it; on macOS with Apple silicon
# it runs vmctl.sh directly, so qemu gets HVF (see vmhost.sh).
#
#   scripts/vm/vm.sh build RELEASE [N] [lite|micro]   image (lite, micro: that one) into ./out
#   scripts/vm/vm.sh build RELEASE N packages   driver packages and signed repository
#                                       (out/pkg-repo-aarch64.tar.gz); the key is the
#                                       file PKG_SIGNING_KEY_FILE
#   scripts/vm/vm.sh shell [COMMAND...]   root shell, or one command, in the VM
#
# Environment: VM_MIN_FREE_GB (15, free host disk needed), VM_MODE
# (docker|native, default by host), VM_DIR (./vm, disk
# and cache of the VM), OUT (./out), VM_FW_DIR (native: UEFI files, default
# the Homebrew share/qemu), and the knobs of vmctl.sh (VM_RELEASE, VM_CPUS,
# VM_MEM, VM_DISK_GB, VM_SSH_PORT, VM_BOOT_WAIT, PKG_ARCH, USB_DEVICE, RELEASE_BUILD),
# PKG_SIGNING_KEY_FILE (~/.config/freebsd-rpi/pkg-signing.key, packages only).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
. "$here/../lib/common.sh"
. "$here/vmhost.sh"

vmDir=${VM_DIR:-$repo/vm}
outDir=${OUT:-$repo/out}
mode=$(vmHostMode)

# The signing key, for the packages step only: a host file, never in the repository.
signingKey=
case " $* " in
*" packages "*)
	signingKey=${PKG_SIGNING_KEY_FILE:-$HOME/.config/freebsd-rpi/pkg-signing.key}
	[ -s "$signingKey" ] || die "no signing key $signingKey (scripts/make-signing-key.sh, or set PKG_SIGNING_KEY_FILE)"
	;;
esac

# runNative ARGS...: vmctl.sh on this host.
runNative() {
	brewShare=/opt/homebrew/share/qemu
	command -v brew > /dev/null 2>&1 && brewShare=$(brew --prefix)/share/qemu
	VM_SIGNING_KEY=$signingKey VM_DIR=$vmDir VM_REPO=$repo VM_OUT=$outDir VM_FW_DIR=${VM_FW_DIR:-$brewShare} \
	    exec sh "$here/vmctl.sh" "$@"
}

# runDocker ARGS...: vmctl.sh in the container.  KVM is passed on when the
# host has it; a terminal only for the shell (docker run -t fails without one).
runDocker() {
	need docker
	say "container image freebsd-rpi-vm"
	docker build -q -t freebsd-rpi-vm -f "$here/Dockerfile" "$repo" > /dev/null
	tty=
	[ "${1:-}" = shell ] && tty=-it
	kvm=
	keyMount=
	[ -z "$signingKey" ] || keyMount="-v $signingKey:/signing.key:ro -e VM_SIGNING_KEY=/signing.key"
	if vmKvm; then kvm="--device ${VM_KVM_DEV:-/dev/kvm}"; fi
	# shellcheck disable=SC2086 # $tty, $kvm and $keyMount are empty or flags
	exec docker run --rm $tty $kvm $keyMount \
	    -v "$vmDir:/vm" -v "$repo:/repo:ro" -v "$outDir:/out" \
	    -e HOST_IDS="$(id -u):$(id -g)" \
	    -e VM_RELEASE -e VM_CPUS -e VM_MEM -e VM_DISK_GB -e VM_SSH_PORT -e VM_BOOT_WAIT \
	    -e PKG_ARCH -e USB_DEVICE -e RELEASE_BUILD \
	    freebsd-rpi-vm "$@"
}

mkdir -p "$vmDir" "$outDir"
vmCheckSpace "$vmDir"
case $mode in
native) runNative "$@" ;;
docker) runDocker "$@" ;;
*) die "VM_MODE must be docker or native, not: $mode" ;;
esac
