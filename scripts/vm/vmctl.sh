#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Runs inside the container of scripts/vm/vm.sh: boots the FreeBSD arm64 VM
# under qemu, copies the repository in, runs the build as root in the guest
# and copies out/ back.
#
#   vmctl.sh build RELEASE [N] [lite|micro]  whole pipeline: fetch, modules, image (lite, micro: that image)
#   vmctl.sh shell [COMMAND...]   root shell (or one command) in the VM
#
# Runs in the container (docker mode) or directly on the host (native mode,
# macOS arm64 with HVF); see vmhost.sh.  Container mounts: /vm (disk, key, cache; persistent), /repo (source, read only),
# /out (result).
# Native mode sets VM_DIR, VM_REPO, VM_OUT, VM_FW_DIR instead.  Environment: VM_RELEASE (FreeBSD VM image, default
# 15.1-RELEASE), VM_CPUS (12), VM_MEM (8G), VM_DISK_GB (40), VM_SSH_PORT
# (2222), VM_BOOT_WAIT (seconds to wait for ssh, 1800), PKG_ARCH, USB_DEVICE and
# RELEASE_BUILD (passed to the build), HOST_IDS (uid:gid to give /vm, /out).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../lib/common.sh"
. "$here/vmhost.sh"
. "$here/vmdisk.sh"

need qemu-system-aarch64 qemu-img ssh ssh-keygen curl xz tar
vmDir=${VM_DIR:-/vm}
vmRelease=${VM_RELEASE:-15.1-RELEASE}
vmDiskGb=${VM_DISK_GB:-40}
vmPort=${VM_SSH_PORT:-2222}
vmWait=${VM_BOOT_WAIT:-1800}
vmPid=
vmLocked=0
vmFw=${VM_FW_DIR:-/usr/share/AAVMF}
vmFirmware "$vmFw"
vmRepo=${VM_REPO:-/repo}
vmOut=${VM_OUT:-/out}

# vmSsh ARGS...: ssh to root in the guest with the build key.
vmSsh() {
	ssh -i "$vmDir/id_ed25519" -p "$vmPort" -o StrictHostKeyChecking=no \
	    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 \
	    -o ServerAliveInterval=30 root@127.0.0.1 "$@"
}

# vmStart: boot the VM in the background (serial console in vmDir/console.log),
# unless one already answers on the ssh port (a second command in the same container).
vmStart() {
	if vmSsh true 2> /dev/null; then
		say "VM already running, reusing it"
		return 0
	fi
	mkdir -p "$vmDir"
	vmDisk
	vmKey
	vmSeed
	[ -f "$vmDir/vars.fd" ] || cp "$vmVars" "$vmDir/vars.fd"
	say "booting FreeBSD $vmRelease ($(vmAccel)): ${VM_CPUS:-12} cpus, ${VM_MEM:-8G}, ssh port $vmPort"
	# shellcheck disable=SC2046 # vmAccel prints separate words
	qemu-system-aarch64 -machine virt $(vmAccel) -smp "${VM_CPUS:-12}" -m "${VM_MEM:-8G}" \
	    -display none -serial "file:$vmDir/console.log" \
	    -drive if=pflash,format=raw,readonly=on,file="$vmCode" \
	    -drive if=pflash,format=raw,file="$vmDir/vars.fd" \
	    -drive if=virtio,format=qcow2,file="$vmDir/disk.qcow2" \
	    -drive if=virtio,format=raw,readonly=on,file="$vmDir/seed.iso" \
	    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$vmPort-:22" \
	    -device virtio-net-pci,netdev=net0,romfile= &
	vmPid=$!
	trap vmStop EXIT
}

# vmWaitSsh: wait until the guest answers ssh, or stop after vmWait seconds.
vmWaitSsh() {
	say "waiting for ssh (first boot grows the disk, takes minutes under TCG)"
	waited=0
	until vmSsh true 2> /dev/null; do
		kill -0 "$vmPid" 2> /dev/null || die "qemu exited, see $vmDir/console.log"
		[ "$waited" -lt "$vmWait" ] || die "no ssh after ${vmWait}s, see $vmDir/console.log"
		sleep "${VM_POLL:-5}"
		waited=$((waited + ${VM_POLL:-5}))
	done
}

# vmStop: power the guest off cleanly, kill qemu if it does not stop; give
# the files back to the host user.  Runs at exit.
vmStop() {
	trap - EXIT
	[ "$vmLocked" = 0 ] || rmdir "$vmDir/build.lock" 2> /dev/null || true
	if [ -n "$vmPid" ] && kill -0 "$vmPid" 2> /dev/null; then
		vmSsh 'shutdown -p now' > /dev/null 2>&1 || true
		for _ in $(seq 1 "${VM_STOP_WAIT:-60}"); do
			kill -0 "$vmPid" 2> /dev/null || break
			sleep 1
		done
		kill "$vmPid" 2> /dev/null || true
	fi
	[ -z "${HOST_IDS:-}" ] || chown -R "$HOST_IDS" "$vmDir" "$vmOut" 2> /dev/null || true
}

# vmLock: one build at a time in a VM: a second one would replace the
# repository copy under the first and power the VM off when it ends.  The
# lock is the directory vmDir/build.lock, removed by vmStop at exit.
vmLock() {
	mkdir -p "$vmDir"
	mkdir "$vmDir/build.lock" 2> /dev/null ||
	    die "another build is running in this VM; if none is, remove $vmDir/build.lock"
	vmLocked=1
	trap vmStop EXIT
	trap 'exit 130' INT TERM
}

# vmSyncList: the top-level entries of the repository that go into the VM:
# everything but .git and the build trees.  Named one by one because
# bsdtar (macOS) matches --exclude patterns anywhere in a path, so
# --exclude=./vm would also drop scripts/vm.
vmSyncList() {
	(cd "$vmRepo" && ls -A) | grep -v -x -E '\.git|vm|cache|work|out'
}

# vmSync: copy the repository into the guest, without the build trees.
vmSync() {
	say "copying the repository into the VM"
	# --no-xattrs: macOS tags files with com.apple.provenance, which FreeBSD's
	# tar cannot restore; COPYFILE_DISABLE keeps macOS from adding ._ files.
	# shellcheck disable=SC2046 # one word per entry, no spaces in the names
	COPYFILE_DISABLE=1 tar --no-xattrs -C "$vmRepo" -cf - $(vmSyncList) |
	    vmSsh 'rm -rf /root/freebsd-rpi && mkdir -p /root/freebsd-rpi && tar --no-xattrs -xf - -C /root/freebsd-rpi'
	vmSsh 'test -f /root/freebsd-rpi/scripts/vm/guest.sh' ||
	    die "the repository did not arrive in the VM (copy failed)"
}

# vmKeyIn / vmKeyOut: the signing key of the packages step goes into the VM
# (VM_SIGNING_KEY, a file of the host) for that step only and is removed after.
vmKeyIn() {
	[ -s "${VM_SIGNING_KEY:-}" ] || die "set VM_SIGNING_KEY to the private key file for the packages step"
	vmSsh 'umask 077; cat > /root/pkg-signing.key' < "$VM_SIGNING_KEY"
}
vmKeyOut() { vmSsh 'rm -f /root/pkg-signing.key' || true; }

# vmBuild RELEASE N KIND: (KIND full, lite, micro or packages) run guest.sh in the VM, then copy /root/out to /out.
vmBuild() {
	vmLock
	vmStart
	vmWaitSsh
	vmSync
	[ "$3" != packages ] || vmKeyIn
	vmStatus=0
	vmSsh "PKG_ARCH=${PKG_ARCH:-aarch64} USB_DEVICE=${USB_DEVICE:-off} RELEASE_BUILD=${RELEASE_BUILD:-0} sh /root/freebsd-rpi/scripts/vm/guest.sh $1 $2 $3" || vmStatus=$?
	[ "$3" != packages ] || vmKeyOut
	[ "$vmStatus" -eq 0 ] || exit "$vmStatus"
	say "copying the image out"
	mkdir -p "$vmOut"
	vmSsh 'tar -cf - -C /root/out .' | tar --no-xattrs -xf - -C "$vmOut"
	say "done: result in $vmOut"
}

case ${1:-} in
build)
	[ $# -ge 2 ] && [ $# -le 4 ] || die "usage: build RELEASE [N] [lite|micro|packages]"
	vmBuild "$2" "${3:-1}" "${4:-full}"
	;;
shell)
	shift
	vmStart
	vmWaitSsh
	vmSsh -t "$@"
	;;
*) die "usage: vmctl.sh build RELEASE [N] [lite|micro|packages] | shell [COMMAND...]" ;;
esac
