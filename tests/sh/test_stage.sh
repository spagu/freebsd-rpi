#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/stage.sh against a fake cache, with stub pkg/kldxref/pw.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=stage
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/release.sh"
. "$REPO/scripts/components.conf"
. "$REPO/scripts/lib/stage.sh"
. "$REPO/scripts/lib/pkgimage.sh"
BIN=$WORK/bin
PATH=$BIN:$PATH
releaseSet 15.1
dir=$WORK/cache

# Fake cache: boot packages extracted, UEFI files, modules, firmware.
fw=$dir/boot/usr/local/share/rpi-firmware
mkdir -p "$fw/overlays" "$dir/boot/usr/local/share/u-boot/u-boot-rpi-arm64" \
    "$dir/uefi/files" "$dir/modules" "$dir/firmware" "$dir/firmware-bt"
for f in $firmwareFiles; do echo "$f" > "$fw/$f"; done
for f in $firmwareOverlays; do echo "$f" > "$fw/overlays/$f"; done
echo uboot > "$dir/boot/usr/local/share/u-boot/u-boot-rpi-arm64/u-boot.bin"
echo uefi > "$dir/uefi/files/RPI_EFI.fd"
echo dtb5 > "$dir/uefi/files/bcm2712-rpi-5-b.dtb"
echo ko > "$dir/modules/cywfm.ko"
echo fw > "$dir/firmware/brcmfmac43455-sdio.raspberrypi,5-model-b.bin"
echo bt > "$dir/firmware-bt/BCM4345C0.hcd"
mkdir -p "$dir/tools-bt/sbin" "$dir/tools-bt/etc/rc.d" "$dir/tools-bt/share/man/man8"
echo tool > "$dir/tools-bt/sbin/rpibtfw"
echo rc > "$dir/tools-bt/etc/rc.d/rpibt"
echo man > "$dir/tools-bt/share/man/man8/rpibt.8.gz"

# Fake repository root: settings files and a licences directory to copy.
repo=$WORK/repo
mkdir -p "$repo/licences"
echo entries > "$repo/licences/README.md"
cp -R "$REPO/files" "$repo/files"

# stageRoot: stub pkg makes a root with a loader; pw and kldxref log.
stub "$BIN" pkg 'while [ "$1" != -r ] || [ "$3" = FreeBSD-base ]; do shift; done; mkdir -p "$2/etc" "$2/boot" "$2/usr/sbin"; echo hccontrol > "$2/usr/sbin/hccontrol"; [ -n "${NO_SYSRC:-}" ] || echo sysrc > "$2/usr/sbin/sysrc"; echo efi > "$2/boot/loader.efi"; echo "$*" > "$2/pkg.log"'
stub "$BIN" kldxref 'echo "kldxref $*" >> "$LOG"'
stub "$BIN" pw 'echo "pw $*" >> "$LOG"'
LOG=$WORK/log
mkdir -p "$WORK/keys/pkgbase-15"
echo key > "$WORK/keys/pkgbase-15/trusted"
KEYS_DIR=$WORK/keys
export LOG KEYS_DIR
root=$WORK/root
(stageRoot "$root") && check ok "stageRoot runs" || check fail "stageRoot"
expectIn "base packages installed" "$root/pkg.log" "$basePackages"
expectFile "signing keys in the root for pkg" "$root/usr/share/keys/pkgbase-15/trusted"
expectIn "the package with sysrc is in the list" "$root/pkg.log" FreeBSD-bsdconfig
expectIn "the Bluetooth base packages are in the list" "$root/pkg.log" "FreeBSD-bluetooth FreeBSD-bluetooth-lib"
case " $baseTools " in *" usr/sbin/hccontrol "*) check ok "hccontrol is a required base tool" ;; *) check fail "hccontrol is not a required base tool" ;; esac
(NO_SYSRC=1 stageRoot "$WORK/rootNoSysrc") 2> "$WORK/noSysrc.err" && check fail "stageRoot without sysrc stops" || check ok "stageRoot without sysrc stops"
expectIn "stageRoot names the missing program" "$WORK/noSysrc.err" "did not install /usr/sbin/sysrc"
for f in firstboot usr/sbin/sysrc etc/fstab etc/rc.conf boot/loader.conf boot/modules/cywfm.ko \
    "boot/firmware/brcmfmac43455-sdio.raspberrypi,5-model-b.bin" \
    usr/local/share/rpibt/firmware/BCM4345C0.hcd usr/sbin/hccontrol \
    usr/local/sbin/rpibtfw usr/local/etc/rc.d/rpibt usr/local/share/man/man8/rpibt.8.gz \
    etc/rc.d/rpi_modules usr/local/share/freebsd-rpi/boards.sh etc/rc.d/rpi_wifi usr/local/share/freebsd-rpi/wifi.sh \
    etc/rc.d/rpi_keys usr/local/share/freebsd-rpi/keys.sh usr/share/doc/freebsd-rpi/licences/README.md; do
	expectFile "root has $f" "$root/$f"
done
expectEq "keys rc script is executable, mode 555" 555 "$(stat -c %a "$root/etc/rc.d/rpi_keys" 2> /dev/null || stat -f %Lp "$root/etc/rc.d/rpi_keys")"
expectEq "rc script is executable, mode 555" 555 "$(stat -c %a "$root/etc/rc.d/rpi_modules" 2> /dev/null || stat -f %Lp "$root/etc/rc.d/rpi_modules")"
expectIn "rpi_modules enabled in rc.conf" "$root/etc/rc.conf" 'rpi_modules_enable="YES"'
expectIn "kldxref on the modules" "$LOG" "kldxref $root/boot/modules"
expectIn "freebsd user" "$LOG" "pw -R $root useradd freebsd -m -G wheel"

# stageBoot
efi=$WORK/efi
(stageBoot "$root" "$efi") && check ok "stageBoot runs" || check fail "stageBoot"
[ ! -e "$efi/rpi-full" ] && check ok "stageBoot (shared with lite) has no rpi-full" || check fail "stageBoot made rpi-full"
stageKeysTemplate "$efi"
for f in $firmwareFiles overlays/mmc.dtbo overlays/disable-bt.dtbo u-boot.bin \
    RPI_EFI.fd bcm2712-rpi-5-b.dtb EFI/BOOT/bootaa64.efi config.txt wifi.conf rpi-full/authorized_keys licences/README.md; do
	expectFile "FAT has $f" "$efi/$f"
done
for s in pi3 pi02; do
	expectEq "[$s] holds the core clock at 250 MHz" 2 "$(sed -n "/^\\[$s\\]/,/^\\[pi4\\]\\|^$/p" "$efi/config.txt" | grep -cE '^core_freq(_min)?=250$')"
done
expectEq "Pi 5 device tree from the UEFI release" dtb5 "$(cat "$efi/bcm2712-rpi-5-b.dtb")"
expectEq "loader is bootaa64.efi" efi "$(cat "$efi/EFI/BOOT/bootaa64.efi")"

# armv7: no drivers in the root; the FAT partition of the stock GENERICSD image.
PKG_ARCH=armv7
releaseSet 15.1
for f in $firmwareFilesArmv7; do echo "$f" > "$fw/$f"; done
mkdir -p "$dir/boot/usr/local/share/u-boot/u-boot-rpi2"
echo uboot2 > "$dir/boot/usr/local/share/u-boot/u-boot-rpi2/u-boot.bin"
mkdir -p "$WORK/keys/pkg"
echo portskey > "$WORK/keys/pkg/trusted"
root7=$WORK/root7
: > "$LOG"
(stageRoot "$root7") && check ok "stageRoot runs (armv7)" || check fail "stageRoot armv7"
for f in firstboot usr/sbin/sysrc etc/fstab etc/rc.conf boot/loader.conf etc/rc.d/rpi_keys usr/local/share/freebsd-rpi/keys.sh \
    usr/share/doc/freebsd-rpi/licences/README.md; do
	expectFile "armv7 root has $f" "$root7/$f"
done
for f in boot/modules etc/rc.d/rpi_modules etc/rc.d/rpi_wifi usr/local/sbin/freebsd-rpi-update usr/local/etc/pkg/repos/freebsd-rpi.conf; do
	[ -e "$root7/$f" ] && check fail "armv7 root has $f" || check ok "armv7 root without $f"
done
grep -q kldxref "$LOG" && check fail "kldxref run for armv7" || check ok "no kldxref for armv7"
expectFile "armv7: ports signing keys in the root for pkg" "$root7/usr/share/keys/pkg/trusted"
expectIn "freebsd user (armv7)" "$LOG" "pw -R $root7 useradd freebsd"
efi7=$WORK/efi7
(stageBoot "$root7" "$efi7") && check ok "stageBoot runs (armv7)" || check fail "stageBoot armv7"
stageKeysTemplate "$efi7"
for f in $firmwareFilesArmv7 overlays/mmc.dtbo EFI/BOOT/bootarm.efi config.txt rpi-full/authorized_keys licences/README.md; do
	expectFile "armv7 FAT has $f" "$efi7/$f"
done
expectEq "u-boot of the Pi 2" uboot2 "$(cat "$efi7/u-boot.bin")"
expectIn "32-bit config.txt" "$efi7/config.txt" "kernel7=u-boot.bin"
for f in RPI_EFI.fd wifi.conf EFI/BOOT/bootaa64.efi armstub8.bin; do
	[ -e "$efi7/$f" ] && check fail "armv7 FAT has $f" || check ok "armv7 FAT without $f"
done
unset PKG_ARCH
finish
