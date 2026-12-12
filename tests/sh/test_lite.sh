#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/litestage.sh, litefat.sh, build-lite.sh and the lite files,
# against a fake scratch root with stub pkg, strip, ldd, kldxref, makefs, mkimg.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=lite
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"
. "$REPO/scripts/components.conf"
. "$REPO/scripts/lib/stage.sh"
. "$REPO/scripts/lib/litestage.sh"
. "$REPO/scripts/lib/litefat.sh"
BIN=$WORK/bin
PATH=$BIN:$PATH
LOG=$WORK/log
export LOG
releaseSet 15.1
repo=$REPO
dir=$WORK/cache

stub "$BIN" strip 'echo "strip $1" >> "$LOG"; case $1 in *badstrip*) exit 1 ;; esac'
stub "$BIN" kldxref 'echo "kldxref $*" >> "$LOG"'
stub "$BIN" ldd 'case $3 in *sshd) printf "/lib/libc.so.7\n/usr/lib/libpam.so.6\nnot a path\n" ;; *) exit 1 ;; esac'
stub "$BIN" pkg 'echo "pkg $*" >> "$LOG"'

# liteStrip: reports a failure, does not stop.
: > "$LOG"
(liteStrip "$WORK/ok") && expectIn "strip called" "$LOG" "strip $WORK/ok" || check fail "strip"
out=$( (liteStrip "$WORK/badstrip") 2>&1) && expectEq "strip failure only noted" "note: not stripped: $WORK/badstrip" "$out" || check fail "liteStrip stopped"

# liteDonor: the package list reaches pkg.
mkdir -p "$WORK/keys/pkgbase-15"
KEYS_DIR=$WORK/keys
export KEYS_DIR
liteDonor "$WORK/donor0"
expectIn "donor installs litePackages" "$LOG" "install -r FreeBSD-base $litePackages"

# Fake scratch root.
d=$WORK/donor
mkdir -p "$d/rescue" "$d/usr/sbin" "$d/usr/bin" "$d/sbin" "$d/lib" "$d/usr/lib" "$d/libexec" "$d/usr/libexec" "$d/etc" "$d/boot/kernel" "$d/boot/lua" "$d/boot/defaults"
echo crunched > "$d/rescue/rescue"
for c in sh init ifconfig dhclient; do ln "$d/rescue/rescue" "$d/rescue/$c"; done
echo script > "$d/rescue/dhclient-script"
for f in usr/sbin/sshd usr/bin/ssh-keygen usr/sbin/wpa_supplicant usr/sbin/ntpd usr/libexec/sshd-session usr/libexec/sshd-auth usr/libexec/getty \
    lib/libc.so.7 usr/lib/libpam.so.6 libexec/ld-elf.so.1 sbin/dhclient-script \
    etc/master.passwd etc/passwd etc/pwd.db etc/spwd.db etc/group etc/termcap.small; do echo "$f" > "$d/$f"; done
echo kernel > "$d/boot/kernel/kernel"
echo wlan > "$d/boot/kernel/wlan.ko"
echo ng > "$d/boot/kernel/netgraph.ko"
echo lua > "$d/boot/lua/loader.lua"
echo def > "$d/boot/defaults/loader.conf"
r=$WORK/root

# liteRescue
out=$( (liteRescue "$WORK/none" "$r") 2>&1) && st=0 || st=$?
expectEq "no rescue stops" "1 error: no /rescue/rescue in the scratch root: is FreeBSD-rescue in litePackages?" "$st $out"
liteRescue "$d" "$r"
expectEq "rescue binary copied" crunched "$(cat "$r/rescue/rescue")"
expectEq "command link in /rescue" rescue "$(readlink "$r/rescue/sh")"
expectEq "command link in /bin" /rescue/sh "$(readlink "$r/bin/sh")"
expectEq "init link in /sbin" /rescue/init "$(readlink "$r/sbin/init")"
[ ! -L "$r/rescue/rescue" ] && check ok "rescue is not linked to itself" || check fail "rescue self link"
[ ! -L "$r/rescue/dhclient-script" ] && check ok "a script of /rescue is not linked to the binary" || check fail "script linked to rescue"
expectEq "script of /rescue copied" script "$(cat "$r/rescue/dhclient-script")"

# liteLibs
expectEq "ldd paths only" "/lib/libc.so.7
/usr/lib/libpam.so.6" "$(liteLibs "$d" usr/sbin/sshd)"
expectEq "ldd failure gives nothing" "" "$(liteLibs "$d" usr/sbin/ntpd)"

# liteExtras: sshd with libs; a program is skipped when rescue has it.
: > "$LOG"
liteExtras "$d" "$r" 2> "$WORK/err"
for f in usr/sbin/sshd usr/bin/ssh-keygen usr/sbin/wpa_supplicant lib/libc.so.7 usr/lib/libpam.so.6 \
    libexec/ld-elf.so.1 sbin/dhclient-script etc/master.passwd etc/group usr/libexec/sshd-session usr/libexec/sshd-auth; do
	expectFile "extras have $f" "$r/$f"
done
expectEq "small termcap where the line editor reads it" etc/termcap.small "$(cat "$r/usr/share/misc/termcap")"
[ ! -L "$r/sbin/dhclient-script" ] && check ok "extra file replaces the link of liteRescue" || check fail "extra file written through a link"
expectEq "dhclient-script is the one of the scratch root" sbin/dhclient-script "$(cat "$r/sbin/dhclient-script")"
expectIn "library stripped" "$LOG" "strip $r/lib/libc.so.7"
expectIn "missing file noted" "$WORK/err" "not in the scratch root: etc/login.conf.db"
touch "$r/rescue/ntpd"
rm -f "$r/usr/sbin/ntpd"
liteExtras "$d" "$r" 2> /dev/null
[ ! -e "$r/usr/sbin/ntpd" ] && check ok "program in /rescue not copied" || check fail "copied a rescue program"
: > "$LOG"
liteExtras "$d" "$r" 2> /dev/null
expectEq "libraries copied once" "" "$(grep -c 'libc.so.7' "$LOG" | grep -v '^0$')"

# liteKernelMods
liteKernelMods "$d" "$r" 2> "$WORK/err"
expectFile "module copied" "$r/boot/kernel/wlan.ko"
[ ! -e "$r/boot/kernel/wlan_ccmp.ko" ] && expectIn "missing module noted" "$WORK/err" "no module wlan_ccmp" || check fail "phantom module"
expectIn "hints for kernel modules" "$LOG" "kldxref $r/boot/kernel"

# liteDrivers
mkdir -p "$dir/modules" "$dir/firmware"
echo ko > "$dir/modules/cywfm.ko"
echo fw > "$dir/firmware/fw.bin"
liteDrivers "$r"
for f in boot/modules/cywfm.ko boot/firmware/fw.bin usr/local/share/freebsd-rpi/boards.sh usr/local/share/freebsd-rpi/wifi.sh; do expectFile "drivers: $f" "$r/$f"; done
expectIn "hints for our modules" "$LOG" "kldxref $r/boot/modules"

# liteEtc
liteEtc "$r"
for f in etc/rc etc/ttys etc/gettytab etc/console-login etc/dhclient-enter-hooks etc/ntp.conf etc/ssh/sshd_config etc/hosts etc/fstab boot/efi tmp var root; do expectFile "etc: $f" "$r/$f"; done
expectEq "rc is executable" 555 "$(stat -c %a "$r/etc/rc" 2> /dev/null || stat -f %Lp "$r/etc/rc")"

# liteBoot and sizes
stub "$BIN" gzip 'for a; do f=$a; done; cat "$f"'
echo ufs > "$r.ufs"
b=$WORK/efi
liteBoot "$d" "$r" "$b"
for f in boot/kernel/kernel boot/lua/loader.lua boot/defaults/loader.conf boot/loader.conf boot/mfsroot.gz rpi-lite/lite.conf; do expectFile "FAT: $f" "$b/$f"; done
expectEq "mfsroot is the packed root" ufs "$(cat "$b/boot/mfsroot.gz")"
[ ! -e "$b/boot/mfsroot" ] && check ok "packed root only" || check fail "unpacked root next to the packed one"
liteRootPack=none liteBoot "$d" "$r" "$WORK/efiRaw"
expectEq "liteRootPack=none: the root as it is" ufs "$(cat "$WORK/efiRaw/boot/mfsroot")"
[ ! -e "$WORK/efiRaw/boot/mfsroot.gz" ] && check ok "liteRootPack=none: no gzip copy" || check fail "gzip copy written"
expectIn "loader asks for the name without .gz" "$b/boot/loader.conf" 'mfsroot_name="/boot/mfsroot"'
expectIn "loader mounts the memory disk" "$b/boot/loader.conf" 'vfs.root.mountfrom="ufs:/dev/md0"'
expectIn "settings file names hostName" "$b/rpi-lite/lite.conf" "hostName="
# liteFirmwareTrim: unused variants removed, the default ones kept.
for f in start.elf start4.elf start_x.elf start4db.elf fixup.dat fixup4cd.dat; do echo fw > "$b/$f"; done
echo "arm_64bit=1" > "$b/config.txt"
liteFirmwareTrim "$b"
expectEq "firmware trimmed to the default files" "fixup.dat start.elf start4.elf" "$(cd "$b" && echo fixup* start*)"
echo " start_x=1" >> "$b/config.txt"
out=$( (liteFirmwareTrim "$b") 2>&1) && st=0 || st=$?
expectEq "config.txt asking for a variant stops" "1 error: config.txt selects a firmware variant: clear liteFirmwareSkip or change config.txt" "$st $out"
grep -Eq '^[[:space:]]*(start_x|start_debug|start_file|fixup_file|camera_auto_detect)=|^[[:space:]]*gpu_mem=16$' "$REPO/files/config.txt" && check fail "our config.txt selects a variant" || check ok "our config.txt selects no variant"
stub "$BIN" du 'case $1 in -sk) printf "%s\t%s\n" "$DUKB" x ;; *) printf "1M\t%s\n" "$3" ;; esac'
DUKB=1000
export DUKB
expectEq "small FAT gets the minimum" 33 "$(liteFatMb "$b")"
DUKB=100000
expectEq "FAT size: files +15% +4 MB" 117 "$(liteFatMb "$b")"

# liteMakeRoot, liteMakeImage
stub "$BIN" makefs 'echo "makefs $*" >> "$LOG"'
stub "$BIN" mkimg 'echo "mkimg $*" >> "$LOG"'
: > "$LOG"
liteMakeRoot "$r"
expectIn "root as UFS" "$LOG" "makefs -t ffs -B little -o version=2 -b 2m -f 200 $r.ufs $r"
DUKB=1000
liteMakeImage "$b" "$WORK/f.fat" "$WORK/i.img"
expectIn "FAT with label EFI" "$LOG" "makefs -t msdos -o fat_type=16 -o volume_label=EFI -s 33m $WORK/f.fat $b"
expectIn "one active FAT partition" "$LOG" "mkimg -s mbr -H 255 -T 63 -a 1 -p fat32lba:=$WORK/f.fat -o $WORK/i.img"

# liteSize, liteReport
mkdir -p "$WORK/sz"
out=$(liteSize "$WORK/sz" "$WORK/none")
expectEq "size line only for what exists" "$(printf "  %8s  %s" 1M "$WORK/sz")" "$out"
out=$(liteReport "$r" "$b" "$d" 2>&1)
case $out in *"kernel modules available"*"wlan.ko"*) check ok "report lists sizes and donor modules" ;; *) check fail "report: $out" ;; esac
mkdir -p "$WORK/emptydonor"
out=$(liteReport "$r" "$b" "$WORK/emptydonor" 2>&1) && check ok "report without donor modules" || check fail "report stopped"

# rc and settings files
rc=$REPO/files/lite/rc
sh -n "$rc" && check ok "rc parses" || check fail "rc syntax"
for k in hostName wlanDevice modulesAdd modulesSkip sshEnable ntpEnable; do expectIn "rc default $k" "$rc" "$k="; done
expectIn "rc reads settings from the FAT partition" "$rc" "/boot/efi/rpi-lite"
expectIn "ttys runs getty with the console entry" "$REPO/files/lite/ttys" '"/usr/libexec/getty console"'
expectIn "gettytab has the default entry getty asks for" "$REPO/files/lite/gettytab" "default:"
expectIn "gettytab: no login, our shell" "$REPO/files/lite/gettytab" ":al=root:lo=/etc/console-login:"
sh -n "$REPO/files/lite/console-login" && check ok "console-login parses" || check fail "console-login syntax"
expectIn "FAT mounted with mount_msdosfs (mount has no -m)" "$rc" "mount_msdosfs -o ro -o noatime -m 0600 -M 0700 /dev/msdosfs/EFI /boot/efi"
expectIn "rc makes Wi-Fi settings from wifi.conf" "$rc" "wifiWrite /boot/efi/wifi.conf /var/run/wpa_supplicant.conf"
expectIn "rc makes the memory root writable" "$rc" "mount -u -o rw /"
expectIn "rc makes the pidfile directory of dhclient" "$rc" "/var/run/dhclient"
case " $liteExtraBins " in *" usr/libexec/getty "*) check ok "lite has getty" ;; *) check fail "lite without getty" ;; esac
case $microBins in *usr/libexec/getty*) check ok "micro has getty" ;; *) check fail "micro without getty" ;; esac
expectIn "dhclient writes resolv.conf itself" "$REPO/files/lite/dhclient-enter-hooks" "resolvconf_enable=NO"
expectIn "rc starts ntpd only when it is there" "$rc" "command -v ntpd"
expectIn "sshd keys only" "$REPO/files/lite/sshd_config" "PasswordAuthentication no"
expectIn "sshd key list on the FAT partition" "$REPO/files/lite/sshd_config" "AuthorizedKeysFile /boot/efi/rpi-lite/authorized_keys"

# build-lite.sh: argument and environment checks.
run() { out=$(sh "$REPO/scripts/build-lite.sh" "$@" 2>&1) && st=0 || st=$?; }
run
expectEq "needs a release" 1 "$st"
run 9.9
expectEq "unsupported release stops" 1 "$st"
for c in pkg makefs mkimg kldxref xz sha256 gzip strip ldd; do stub "$BIN" "$c" 'exit 0'; done
stub "$BIN" id 'echo 1000'
run 15.1
case $out in *"run as root"*) check ok "needs root" ;; *) check fail "root check: $out" ;; esac
stub "$BIN" id 'echo 0'
CACHE=$WORK/nocache run 15.1
case $out in *"no boot files"*) check ok "needs fetch" ;; *) check fail "fetch check: $out" ;; esac
mkdir -p "$WORK/c2/15.1/boot"
CACHE=$WORK/c2 run 15.1
case $out in *"no modules"*) check ok "needs modules" ;; *) check fail "modules check: $out" ;; esac
rm -f "$BIN/sha256"
CACHE=$WORK/c2 run 15.1
case $out in *"missing command: sha256"*) check ok "needs its tools" ;; *) check fail "need: $out" ;; esac

# build-lite.sh end to end with stubs: fake cache, fake scratch root, licence manifest of the repository.
c=$WORK/c3/15.1
fw=$c/boot/usr/local/share/rpi-firmware
mkdir -p "$fw/overlays" "$c/boot/usr/local/share/u-boot/u-boot-rpi-arm64" "$c/uefi/files" "$c/modules" "$c/firmware"
for f in $firmwareFiles; do echo "$f" > "$fw/$f"; done
for f in $firmwareOverlays; do echo "$f" > "$fw/overlays/$f"; done
echo uboot > "$c/boot/usr/local/share/u-boot/u-boot-rpi-arm64/u-boot.bin"
echo uefi > "$c/uefi/files/RPI_EFI.fd"
echo dtb5 > "$c/uefi/files/bcm2712-rpi-5-b.dtb"
echo ko > "$c/modules/cywfm.ko"
echo fw > "$c/firmware/fw.bin"
echo efi > "$d/boot/loader.efi"
DONOR=$d
export DONOR
stub "$BIN" pkg 'while [ "$1" != -r ]; do shift; done; mkdir -p "$2"; cp -R "$DONOR"/. "$2"/'
stub "$BIN" mkimg 'for a; do o=$a; done; echo img > "$o"'
stub "$BIN" makefs 'eval "o=\${$(($# - 1))}"; echo fs > "$o"'
stub "$BIN" sha256 'echo "sum $2"'
stub "$BIN" xz 'for a; do f=$a; done; echo packed > "$f.xz"'
stub "$BIN" du 'echo "1K x"'
w=$WORK
out=$(CACHE=$w/c3 WORK=$w/w3 OUT=$w/o3 sh "$REPO/scripts/build-lite.sh" 15.1 4 2>&1) && st=0 || st=$?
expectEq "build-lite runs" 0 "$st"
expectFile "lite image" "$WORK/o3/freebsd-rpi-lite-15.1-4.img"
expectFile "lite download copy" "$WORK/o3/freebsd-rpi-lite-15.1-4.img.xz"
expectEq "lite image checksum" "sum freebsd-rpi-lite-15.1-4.img" "$(cat "$WORK/o3/freebsd-rpi-lite-15.1-4.img.sha256")"
expectFile "FAT has the kernel" "$WORK/w3/lite-15.1/efi/boot/kernel/kernel"
expectFile "FAT has the Wi-Fi settings template" "$WORK/w3/lite-15.1/efi/wifi.conf"
case $out in *"licence check of the staged files"*"sizes"*"download:"*) check ok "build-lite steps in order, sizes reported" ;; *) check fail "steps: $out" ;; esac
expectFile "lite root has /rescue" "$WORK/w3/lite-15.1/root/rescue/rescue"
expectFile "lite root is packed" "$WORK/w3/lite-15.1/efi/boot/mfsroot.gz"

# micro variant: no /rescue, the programs of microBins, the root not packed.
for f in $microBins; do mkdir -p "$d/$(dirname "$f")"; echo "$f" > "$d/$f"; done
out=$(CACHE=$w/c3 WORK=$w/w3 OUT=$w/o3 sh "$REPO/scripts/build-lite.sh" 15.1 5 micro 2>&1) && st=0 || st=$?
expectEq "build-lite micro runs" 0 "$st"
expectFile "micro image" "$WORK/o3/freebsd-rpi-micro-15.1-5.img"
expectFile "micro download copy" "$WORK/o3/freebsd-rpi-micro-15.1-5.img.xz"
m=$WORK/w3/micro-15.1
[ ! -e "$m/root/rescue" ] && check ok "micro root has no /rescue" || check fail "micro root has /rescue"
for f in sbin/init bin/sh sbin/mount_msdosfs sbin/dhclient usr/sbin/sshd usr/libexec/sshd-session usr/sbin/wpa_supplicant; do expectFile "micro root: $f" "$m/root/$f"; done
[ ! -e "$m/root/usr/sbin/ntpd" ] && check ok "micro root has no ntpd" || check fail "micro root has ntpd"
expectFile "micro root is not packed" "$m/efi/boot/mfsroot"
[ ! -e "$m/efi/boot/mfsroot.gz" ] && check ok "micro: no mfsroot.gz" || check fail "micro: mfsroot.gz"
case " $microPackages " in *" FreeBSD-rescue "* | *" FreeBSD-ntp "*) check fail "microPackages name rescue or ntp" ;; *) check ok "microPackages without rescue and ntp" ;; esac
out=$(CACHE=$w/c3 WORK=$w/w3 OUT=$w/o3 sh "$REPO/scripts/build-lite.sh" 15.1 5 nano 2>&1) && st=0 || st=$?
expectEq "unknown variant stops" "1 error: unknown variant: nano (lite or micro)" "$st $out"
finish
