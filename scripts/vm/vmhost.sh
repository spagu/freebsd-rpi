# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# What the host can do for the build VM: run qemu natively (macOS on Apple
# silicon with HVF) or in a container, and which accelerator qemu gets.
# Sourced by vm.sh and vmctl.sh, never run.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# vmHostMode: "native" on macOS arm64 (docker there runs a Linux VM without
# HVF, so qemu inside it would fall back to slow emulation), else "docker".
# VM_MODE=native|docker overrides.
vmHostMode() {
	if [ -n "${VM_MODE:-}" ]; then
		echo "$VM_MODE"
	elif [ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ]; then
		echo native
	else
		echo docker
	fi
}

# vmKvm: true when this is an aarch64 Linux host with a usable /dev/kvm
# (VM_KVM_DEV overrides the device path).
vmKvm() {
	[ "$(uname -s)" = Linux ] && [ "$(uname -m)" = aarch64 ] && [ -w "${VM_KVM_DEV:-/dev/kvm}" ]
}

# vmAccel: the qemu accelerator and CPU arguments: HVF on macOS arm64, KVM
# on aarch64 Linux, otherwise TCG emulation (x86-64 hosts).
vmAccel() {
	if [ "$(uname -s)" = Darwin ] && [ "$(uname -m)" = arm64 ]; then
		echo "-accel hvf -cpu host"
	elif vmKvm; then
		echo "-accel kvm -cpu host"
	else
		echo "-accel tcg -cpu max"
	fi
}

# vmFirmware DIR: set vmCode and vmVars, the UEFI code and variable store
# in DIR: Debian/Ubuntu names (AAVMF) or the edk2 names of the qemu package
# (Homebrew: share/qemu).
vmFirmware() {
	if [ -f "$1/AAVMF_CODE.fd" ]; then
		vmCode=$1/AAVMF_CODE.fd
		vmVars=$1/AAVMF_VARS.fd
	else
		vmCode=$1/edk2-aarch64-code.fd
		vmVars=$1/edk2-arm-vars.fd
	fi
}

# vmFreeGb DIR: whole gigabytes free on the file system of DIR.
vmFreeGb() {
	df -Pk "$1" | awk 'NR == 2 { print int($4 / 1048576) }'
}

# vmCheckSpace DIR: stop before qemu starts when the host disk of DIR has
# less than VM_MIN_FREE_GB (default 15) free: the VM disk grows while the
# build runs, and a full host disk kills qemu halfway.
vmCheckSpace() {
	vmFree=$(vmFreeGb "$1")
	[ "${vmFree:-0}" -ge "${VM_MIN_FREE_GB:-15}" ] ||
	    die "only ${vmFree:-0} GB free on the disk of $1; the build VM needs ${VM_MIN_FREE_GB:-15} GB (free space, or VM_MIN_FREE_GB=...)"
}
