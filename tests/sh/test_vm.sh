#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/vm/: disk preparation (vmdisk.sh), VM control (vmctl.sh), the guest
# script and the docker wrapper, with stub commands.  No docker, qemu or
# network needed.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016,SC2034,SC2154
NAME=vm
. "$(dirname "$0")/lib.sh"
mktmp
# The space check has its own test below; elsewhere the host disk does not matter.
export VM_MIN_FREE_GB=0
BIN=$WORK/bin
S=$REPO/scripts/vm
export WORK LOG="$WORK/log" PATH="$BIN:$PATH"
: > "$LOG"

# Stub commands.  curl serves $SERVE/<basename> for any URL; xz is cat.
stub "$BIN" curl 'for a; do u=$a; done; case $u in *CHECKSUM*) cp "$SERVE/CHECKSUM.SHA256" "$3" ;; *) cp "$SERVE/img.xz" "$3" ;; esac'
stub "$BIN" xz 'cat "$2"'
stub "$BIN" qemu-img 'echo "qemu-img $*" >> "$LOG"'
stub "$BIN" ssh-keygen 'for a; do k=$a; done; echo key > "$k"; echo pubkey > "$k.pub"'
stub "$BIN" genisoimage 'echo "genisoimage $*" >> "$LOG"; echo iso > "$3"'
stub "$BIN" chown 'echo "chown $*" >> "$LOG"'
stub "$BIN" qemu-system-aarch64 'echo "qemu $*" >> "$LOG"; case ${QEMU_FAIL:-} in 1) exit 1 ;; esac; echo $$ > "$WORK/qemu.pid"; exec sleep 30'
# ssh: "true" fails before qemu runs, once more when SSH_FLAKY, always when
# SSH_DOWN, never when SSH_UP (a VM already running); shutdown stops qemu
# unless SSH_STUCK; a tar request answers with a tarball.
stub "$BIN" ssh 'echo "ssh $*" >> "$LOG"
for a; do last=$a; done
case $last in
true) [ -z "${SSH_UP:-}" ] || exit 0
      [ -z "${SSH_DOWN:-}" ] || { sleep 1; exit 1; }
      [ -f "$WORK/qemu.pid" ] || exit 1
      if [ -n "${SSH_FLAKY:-}" ] && [ ! -f "$WORK/flaky" ]; then touch "$WORK/flaky"; exit 1; fi ;;
"shutdown -p now") [ -n "${SSH_STUCK:-}" ] || kill "$(cat "$WORK/qemu.pid")" ;;
"tar -cf - -C /root/out .") tar -cf - -C "$WORK/guestout" . ;;
"test -f /root/freebsd-rpi/scripts/vm/guest.sh") [ -z "${SYNC_FAIL:-}" ] || exit 1 ;;
*"scripts/vm/guest.sh "*) [ -z "${GUEST_FAIL:-}" ] || exit 3 ;;
*"tar --no-xattrs -xf - -C /root/freebsd-rpi") rm -rf "$WORK/guestin"; mkdir -p "$WORK/guestin"; tar -xf - -C "$WORK/guestin" ;;
esac
exit 0'

# --- vmdisk.sh ----------------------------------------------------------
mkdir -p "$WORK/serve" "$WORK/guestout"
echo disk > "$WORK/serve/img.xz"
img=FreeBSD-15.1-RELEASE-arm64-aarch64-BASIC-CLOUDINIT-ufs.qcow2
sum=$(sha256sum "$WORK/serve/img.xz" | cut -d ' ' -f 1)
echo "SHA256 ($img.xz) = $sum" > "$WORK/serve/CHECKSUM.SHA256"
export SERVE="$WORK/serve"

# shellcheck disable=SC1091
. "$REPO/scripts/lib/common.sh"
# shellcheck disable=SC1091
. "$S/vmdisk.sh"
vmDir=$WORK/vm1 vmRelease=15.1-RELEASE vmDiskGb=40
mkdir -p "$vmDir"
expectEq "image name" "$img" "$(vmImageName)"

(vmDisk) > "$WORK/o" 2>&1
expectFile "disk.qcow2 made" "$vmDir/disk.qcow2"
expectIn "disk resized" "$LOG" "qemu-img resize -q $vmDir/disk.qcow2.part 40G"
expectEq "disk content" disk "$(cat "$vmDir/disk.qcow2")"
: > "$LOG"
(vmDisk) > /dev/null 2>&1
[ ! -s "$LOG" ] && check ok "existing disk reused, no download or resize" || check fail "existing disk touched"

vmDir=$WORK/vm2
mkdir -p "$vmDir"
cp "$SERVE/img.xz" "$vmDir/$img.xz"
cp "$SERVE/CHECKSUM.SHA256" "$vmDir/"
(vmDisk) > /dev/null 2>&1
expectFile "verified download kept, no new download" "$vmDir/disk.qcow2"

vmDir=$WORK/vm3
mkdir -p "$vmDir"
echo "SHA256 (other.xz) = 00" > "$vmDir/CHECKSUM.SHA256"
out=$( (vmDownload) 2>&1) && st=0 || st=$?
expectEq "image missing from CHECKSUM.SHA256 stops" 1 "$st"
case $out in *"is not in"*) check ok "missing entry message" ;; *) check fail "missing entry message: $out" ;; esac

vmDir=$WORK/vm4
mkdir -p "$vmDir"
echo "SHA256 ($img.xz) = 0000" > "$SERVE/CHECKSUM.SHA256"
out=$( (vmDownload) 2>&1) && st=0 || st=$?
expectEq "checksum mismatch stops" 1 "$st"
case $out in *"checksum mismatch"*) check ok "mismatch message" ;; *) check fail "mismatch message: $out" ;; esac
echo "SHA256 ($img.xz) = $sum" > "$SERVE/CHECKSUM.SHA256"

stub "$BIN" curl 'exit 22'
vmDir=$WORK/vm5
mkdir -p "$vmDir"
out=$( (vmDownload) 2>&1) && st=0 || st=$?
expectEq "checksum download failure stops" 1 "$st"
echo "SHA256 ($img.xz) = $sum" > "$vmDir/CHECKSUM.SHA256"
out=$( (vmDownload) 2>&1) && st=0 || st=$?
expectEq "image download failure stops" 1 "$st"
case $out in *"download failed"*) check ok "download failure message" ;; *) check fail "download failure: $out" ;; esac

vmDir=$WORK/vm6
mkdir -p "$vmDir"
vmKey
vmKey
expectEq "key made once" key "$(cat "$vmDir/id_ed25519")"
vmSeed
expectIn "seed user-data has the key" "$vmDir/seed/user-data" "- pubkey"
expectIn "seed meta-data" "$vmDir/seed/meta-data" "instance-id"
expectIn "seed labelled cidata" "$LOG" "-volid cidata"
: > "$LOG"
vmSeed
[ ! -s "$LOG" ] && check ok "seed made once" || check fail "seed made twice"

# --- vmctl.sh -----------------------------------------------------------
stub "$BIN" curl 'for a; do u=$a; done; case $u in *CHECKSUM*) cp "$SERVE/CHECKSUM.SHA256" "$3" ;; *) cp "$SERVE/img.xz" "$3" ;; esac'
mkdir -p "$WORK/fw" "$WORK/repo" "$WORK/out"
echo code > "$WORK/fw/AAVMF_CODE.fd"
echo vars > "$WORK/fw/AAVMF_VARS.fd"
echo file > "$WORK/repo/Makefile"
echo built > "$WORK/guestout/img"
export VM_FW_DIR="$WORK/fw" VM_REPO="$WORK/repo" VM_OUT="$WORK/out" VM_POLL=0 VM_STOP_WAIT=1
run() { rm -f "$WORK/qemu.pid" "$WORK/flaky"; out=$(sh "$S/vmctl.sh" "$@" 2>&1) && st=0 || st=$?; }

export VM_DIR="$WORK/ctl1" HOST_IDS=1000:1000
run build 15.1 2
expectEq "build runs" 0 "$st"
expectFile "image copied out" "$WORK/out/img"
[ ! -e "$VM_DIR/build.lock" ] && check ok "build lock removed at the end" || check fail "build lock left"
mkdir "$VM_DIR/build.lock"
run build 15.1 2
expectEq "second build in the same VM stops" "1 error: another build is running in this VM; if none is, remove $VM_DIR/build.lock" "$st $out"
expectFile "lock of the other build kept" "$VM_DIR/build.lock"
rmdir "$VM_DIR/build.lock"
run build 15.1 2
expectIn "qemu: 12 cpus 8G" "$LOG" "-smp 12 -m 8G"
expectIn "qemu: ssh port forward" "$LOG" "hostfwd=tcp:127.0.0.1:2222-:22"
expectIn "build number and release passed" "$LOG" "sh /root/freebsd-rpi/scripts/vm/guest.sh 15.1 2"
expectIn "repository copied in without extended attributes (macOS)" "$LOG" "tar --no-xattrs -xf - -C /root/freebsd-rpi"
expectIn "USB_DEVICE default off" "$LOG" "USB_DEVICE=off RELEASE_BUILD=0"
expectIn "guest powered off" "$LOG" "shutdown -p now"
expectIn "files given back to the host user" "$LOG" "chown -R 1000:1000"
expectFile "vars copied" "$VM_DIR/vars.fd"

# vmSyncList: top-level entries only, so scripts/vm is never dropped
# (bsdtar would drop it with --exclude=./vm).
mkdir -p "$WORK/repo/.git" "$WORK/repo/vm" "$WORK/repo/cache" "$WORK/repo/work" "$WORK/repo/out" "$WORK/repo/scripts/vm"
echo g > "$WORK/repo/scripts/vm/guest.sh"
echo d > "$WORK/repo/vm/disk.qcow2"
export VM_DIR="$WORK/ctl-list"
run build 15.1 1
expectFile "scripts/vm reaches the guest" "$WORK/guestin/scripts/vm/guest.sh"
[ ! -e "$WORK/guestin/vm" ] && [ ! -e "$WORK/guestin/.git" ] && check ok "vm/ and .git stay out" || check fail "build trees copied"
export VM_DIR="$WORK/ctl-sync"
SYNC_FAIL=1 run build 15.1 1
expectEq "copy that did not arrive stops" "1" "$st"
case $out in *"the repository did not arrive in the VM"*) check ok "copy failure named" ;; *) check fail "copy failure: $out" ;; esac

: > "$LOG"
: > "$LOG"
run build 15.1 2 lite
expectIn "lite kind passed to the guest" "$LOG" "guest.sh 15.1 2 lite"
: > "$LOG"
run build 15.1 2 micro
expectIn "micro kind passed to the guest" "$LOG" "guest.sh 15.1 2 micro"
# packages kind: the signing key goes in for this step only and is removed after.
echo key > "$WORK/pkg.key"
: > "$LOG"
VM_SIGNING_KEY="$WORK/pkg.key" run build 15.1 1 packages
expectEq "packages build runs" 0 "$st"
expectIn "packages kind passed to the guest" "$LOG" "guest.sh 15.1 1 packages"
expectIn "key put into the VM" "$LOG" "umask 077; cat > /root/pkg-signing.key"
expectIn "key removed again" "$LOG" "rm -f /root/pkg-signing.key"
: > "$LOG"
GUEST_FAIL=1 VM_SIGNING_KEY="$WORK/pkg.key" run build 15.1 1 packages
expectEq "failed packages step fails the build" 3 "$st"
expectIn "key removed after a failure" "$LOG" "rm -f /root/pkg-signing.key"
run build 15.1 1 packages
expectEq "packages without a key stop" 1 "$st"
GUEST_FAIL=1 run build 15.1 1
expectEq "failed image step fails the build" 3 "$st"
SSH_FLAKY=1 USB_DEVICE=serial RELEASE_BUILD=1 VM_CPUS=4 VM_MEM=2G VM_SSH_PORT=2299 run build 15.1
expectEq "build after a failed first ssh try" 0 "$st"
expectIn "knobs: USB_DEVICE and RELEASE_BUILD" "$LOG" "USB_DEVICE=serial RELEASE_BUILD=1"
expectIn "knobs: cpus, memory, port" "$LOG" "-smp 4 -m 2G"
expectIn "ssh port knob" "$LOG" "-p 2299"

SSH_STUCK=1 run build 15.1
expectEq "stuck guest: qemu killed, build still ok" 0 "$st"

SSH_DOWN=1 VM_BOOT_WAIT=0 run build 15.1
expectEq "no ssh stops" 1 "$st"
case $out in *"no ssh after 0s"*) check ok "no ssh message" ;; *) check fail "no ssh: $out" ;; esac

QEMU_FAIL=1 SSH_DOWN=1 run build 15.1
expectEq "qemu exit stops" 1 "$st"
case $out in *"qemu exited"*) check ok "qemu exit message" ;; *) check fail "qemu exit: $out" ;; esac

unset HOST_IDS
: > "$LOG"
run shell
expectEq "shell runs" 0 "$st"
expectIn "shell asks ssh for a terminal" "$LOG" "-t"
case $(cat "$LOG") in *chown*) check fail "chown without HOST_IDS" ;; *) check ok "no chown without HOST_IDS" ;; esac

: > "$LOG"
SSH_UP=1 run shell uname -a
expectIn "shell passes the command" "$LOG" "uname -a"
case $(cat "$LOG") in *"qemu "*) check fail "running VM must be reused" ;; *) check ok "running VM reused, no second qemu" ;; esac
expectIn "reuse message" /dev/stdin "VM already running" <<MSG
$out
MSG

run build
expectEq "build needs a release" 1 "$st"
run frobnicate
expectEq "unknown command" 1 "$st"
case $out in *usage*) check ok "usage message" ;; *) check fail "usage: $out" ;; esac

# --- guest.sh -----------------------------------------------------------
stub "$BIN" make 'echo "make $* CACHE=$CACHE WORK=$WORK OUT=$OUT" >> "$LOG"'
# guest.sh removes old images in /root/out: on a Linux host /root is not
# readable by the user, so a real rm fails there (EACCES); stub it here.
stub "$BIN" rm 'echo "rm $*" >> "$LOG.rm"'
: > "$LOG"
out=$(sh "$S/guest.sh" 15.1 3 2>&1) && st=0 || st=$?
expectEq "guest.sh runs" 0 "$st"
expectIn "guest.sh drops the images of earlier builds in the VM" "$S/guest.sh" 'rm -f "$OUT"/freebsd-rpi-*.img*'
expectEq "guest.sh runs three steps" 3 "$(grep -c '^make ' "$LOG")"
expectIn "guest.sh image step" "$LOG" "make image RELEASE=15.1 BUILD=3 ARCH=aarch64 CACHE=/root/cache WORK=/root/work OUT=/root/out"
out=$(sh "$S/guest.sh" 2>&1) && st=0 || st=$?
expectEq "guest.sh needs two arguments" 1 "$st"
: > "$LOG"
sh "$S/guest.sh" 15.1 3 lite > /dev/null 2>&1
expectIn "guest.sh lite step" "$LOG" "make image-lite RELEASE=15.1 BUILD=3 ARCH=aarch64 CACHE=/root/cache WORK=/root/work OUT=/root/out"
: > "$LOG"
sh "$S/guest.sh" 15.1 3 micro > /dev/null 2>&1
expectIn "guest.sh micro step" "$LOG" "make image-micro RELEASE=15.1 BUILD=3 ARCH=aarch64 CACHE=/root/cache WORK=/root/work OUT=/root/out"
expectIn "guest.sh removes the old images" "$LOG.rm" "rm -f /root/out/freebsd-rpi-*.img*"
: > "$LOG"
PKG_ARCH=armv7 sh "$S/guest.sh" 15.1 3 > /dev/null 2>&1
expectIn "guest.sh armv7: fetch for armv7" "$LOG" "make fetch RELEASE=15.1 ARCH=armv7"
expectIn "guest.sh armv7: image for armv7" "$LOG" "make image RELEASE=15.1 BUILD=3 ARCH=armv7"
expectEq "guest.sh armv7: no modules step" 0 "$(grep -c '^make modules' "$LOG")"
out=$(PKG_ARCH=armv7 sh "$S/guest.sh" 15.1 3 lite 2>&1) && st=0 || st=$?
expectEq "guest.sh armv7: the full image only" 1 "$st"
/bin/rm -f "$BIN/rm"
out=$(sh "$S/guest.sh" 15.1 3 huge 2>&1) && st=0 || st=$?
expectEq "guest.sh refuses an unknown kind" 1 "$st"

: > "$LOG"
sh "$S/guest.sh" 15.1 1 packages > /dev/null 2>&1
expectEq "guest.sh packages: packages and repo only" 2 "$(grep -c '^make ' "$LOG")"
expectIn "guest.sh packages step" "$LOG" "make packages RELEASE=15.1"
expectIn "guest.sh repo step" "$LOG" "make repo RELEASE=15.1"

# --- vmhost.sh: detection --------------------------------------------------
# shellcheck disable=SC1091
. "$S/vmhost.sh"
stub "$BIN" uname 'case $1 in -s) echo "$FAKE_S" ;; -m) echo "$FAKE_M" ;; esac'
touch "$WORK/kvm"
mode() { FAKE_S=$1 FAKE_M=$2 vmHostMode; }
accel() { FAKE_S=$1 FAKE_M=$2 VM_KVM_DEV=${3:-$WORK/nokvm} vmAccel; }
expectEq "macOS arm64 runs native" native "$(mode Darwin arm64)"
expectEq "Linux x86_64 uses docker" docker "$(mode Linux x86_64)"
expectEq "Linux aarch64 uses docker" docker "$(mode Linux aarch64)"
expectEq "macOS x86_64 uses docker" docker "$(mode Darwin x86_64)"
expectEq "VM_MODE overrides" native "$(VM_MODE=native mode Linux x86_64)"
expectEq "macOS arm64: HVF" "-accel hvf -cpu host" "$(accel Darwin arm64)"
expectEq "Linux aarch64 with kvm: KVM" "-accel kvm -cpu host" "$(accel Linux aarch64 "$WORK/kvm")"
expectEq "Linux aarch64 without kvm: TCG" "-accel tcg -cpu max" "$(accel Linux aarch64)"
expectEq "Linux x86_64: TCG" "-accel tcg -cpu max" "$(accel Linux x86_64 "$WORK/kvm")"
mkdir -p "$WORK/fw2"
vmFirmware "$WORK/fw"
expectEq "Debian firmware names" "$WORK/fw/AAVMF_CODE.fd $WORK/fw/AAVMF_VARS.fd" "$vmCode $vmVars"
vmFirmware "$WORK/fw2"
expectEq "edk2 firmware names" "$WORK/fw2/edk2-aarch64-code.fd $WORK/fw2/edk2-arm-vars.fd" "$vmCode $vmVars"

# vmctl: the qemu command line for each accelerator, edk2 firmware names.
echo code > "$WORK/fw2/edk2-aarch64-code.fd"
echo vars > "$WORK/fw2/edk2-arm-vars.fd"
# ctl2 NAME SYS ARCH: build with the edk2 firmware as that host.
ctl2() {
	: > "$LOG"
	export FAKE_S="$2" FAKE_M="$3"
	VM_DIR="$WORK/ctl2$1" VM_FW_DIR="$WORK/fw2" run build 15.1
}
ctl2 mac Darwin arm64
expectIn "macOS command line: HVF" "$LOG" "-machine virt -accel hvf -cpu host"
expectIn "edk2 code file on the command line" "$LOG" "file=$WORK/fw2/edk2-aarch64-code.fd"
ctl2 x86 Linux x86_64
expectIn "x86-64 command line: TCG" "$LOG" "-machine virt -accel tcg -cpu max"

# vmMakeIso: genisoimage, then mkisofs, else an error.
rm "$BIN/genisoimage"
hash -r
stub "$BIN" mkisofs 'echo "mkisofs $*" >> "$LOG"; echo iso > "$3"'
: > "$LOG"
vmMakeIso "$WORK/seed" "$WORK/o.iso"
expectIn "mkisofs used when genisoimage is missing" "$LOG" "mkisofs -quiet -output $WORK/o.iso -volid cidata"
rm "$BIN/mkisofs"
hash -r
stub "$BIN" hdiutil 'echo "hdiutil $*" >> "$LOG"'
: > "$LOG"
vmMakeIso "$WORK/seed" "$WORK/o.iso"
expectIn "hdiutil on macOS without mkisofs" "$LOG" "hdiutil makehybrid -quiet -iso -joliet -default-volume-name cidata -o $WORK/o.iso $WORK/seed"
rm "$BIN/hdiutil"
hash -r
out=$( (PATH=$WORK/nodocker vmMakeIso "$WORK/seed" "$WORK/o.iso") 2>&1) && st=0 || st=$?
expectEq "no ISO tool stops" "1 error: missing command: genisoimage, mkisofs or hdiutil" "$st $out"

# --- vm.sh --------------------------------------------------------------
mkdir -p "$WORK/nodocker"
for t in dirname mkdir df awk; do ln -s "$(command -v $t)" "$WORK/nodocker/$t"; done
out=$(VM_MODE=docker PATH=$WORK/nodocker /bin/sh "$S/vm.sh" build 15.1 2>&1) && st=0 || st=$?
expectEq "vm.sh needs docker" "1 error: missing command: docker" "$st $out"
stub "$BIN" docker 'echo "docker $*" >> "$LOG"'
# Host disk space: checked before anything starts.
out=$(VM_MODE=docker VM_DIR="$WORK/hvm" VM_MIN_FREE_GB=99999999 sh "$S/vm.sh" build 15.1 2>&1) && st=0 || st=$?
case "$st $out" in "1 error: only "*" GB free on the disk of $WORK/hvm; the build VM needs 99999999 GB"*) check ok "full host disk stops before qemu" ;; *) check fail "space check: $st $out" ;; esac
# shellcheck disable=SC2329 # df is called by vmFreeGb
expectEq "free space in whole GB" 1 "$(df() { printf 'h\nfs 1 1 1048576 1%% /\n'; }; vmFreeGb /)"
: > "$LOG"
VM_MODE=docker VM_DIR="$WORK/hvm" OUT="$WORK/hout" sh "$S/vm.sh" build 15.1 > /dev/null 2>&1
expectIn "docker build of the container" "$LOG" "docker build -q -t freebsd-rpi-vm -f $S/Dockerfile"
expectIn "docker run mounts" "$LOG" "-v $WORK/hvm:/vm -v $REPO:/repo:ro -v $WORK/hout:/out"
expectIn "docker run passes the command" "$LOG" "freebsd-rpi-vm build 15.1"
case $(grep '^docker run' "$LOG") in *" -it "*) check fail "build must not ask for a tty" ;; *) check ok "build without tty" ;; esac
VM_MODE=docker sh "$S/vm.sh" shell > /dev/null 2>&1
expectIn "shell gets a tty" "$LOG" "run --rm -it"
# KVM device passed to the container, bad mode, native run.
: > "$LOG"
FAKE_S=Linux FAKE_M=aarch64 VM_KVM_DEV="$WORK/kvm" VM_MODE=docker sh "$S/vm.sh" build 15.1 > /dev/null 2>&1
expectIn "docker run gets the KVM device" "$LOG" "--device $WORK/kvm"
out=$(HOME=$WORK/nohome VM_MODE=docker sh "$S/vm.sh" build 15.1 1 packages 2>&1) && st=0 || st=$?
expectEq "vm.sh packages needs the key file" "1 error: no signing key $WORK/nohome/.config/freebsd-rpi/pkg-signing.key (scripts/make-signing-key.sh, or set PKG_SIGNING_KEY_FILE)" "$st $out"
: > "$LOG"
PKG_SIGNING_KEY_FILE="$WORK/pkg.key" VM_MODE=docker VM_DIR="$WORK/hvm" OUT="$WORK/hout" sh "$S/vm.sh" build 15.1 1 packages > /dev/null 2>&1
expectIn "docker run mounts the key read-only" "$LOG" "-v $WORK/pkg.key:/signing.key:ro -e VM_SIGNING_KEY=/signing.key"
out=$(VM_MODE=bogus sh "$S/vm.sh" build 15.1 2>&1) && st=0 || st=$?
expectEq "bad VM_MODE stops" "1 error: VM_MODE must be docker or native, not: bogus" "$st $out"
# native: vmctl.sh runs on the host with the host paths; Homebrew firmware dir.
stub "$BIN" brew 'echo /brew'
: > "$LOG"
FAKE_S=Darwin FAKE_M=arm64 VM_DIR="$WORK/nvm" OUT="$WORK/nout" VM_FW_DIR="$WORK/fw2" SSH_UP=1 sh "$S/vm.sh" shell echo hi > /dev/null 2>&1
expectIn "native run goes to ssh, not docker" "$LOG" "ssh -i $WORK/nvm/id_ed25519"
rm "$BIN/brew"
FAKE_S=Darwin FAKE_M=arm64 VM_DIR="$WORK/nvm" OUT="$WORK/nout" SSH_UP=1 sh "$S/vm.sh" shell echo hi > /dev/null 2>&1
expectIn "native run without brew still works" "$LOG" "echo hi"
finish
