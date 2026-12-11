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

# Fake repository root with licences.
repo=$WORK/repo
mkdir -p "$repo/licences"
cp -R "$REPO/files" "$repo/files"

# checkLicences
out=$( (checkLicences) 2>&1) || true
expectEq "no licence text stops the build" "error: no licence text: licences/freebsd/LICENCE" "$out"
for lc in $licenceComponents; do
	mkdir -p "$repo/licences/$lc"
	echo text > "$repo/licences/$lc/LICENCE"
done
out=$( (checkLicences) 2>&1) || true
expectEq "no README entry stops the build" "error: no entry for freebsd in licences/README.md" "$out"
for lc in $licenceComponents; do echo "- licences/$lc/LICENCE" >> "$repo/licences/README.md"; done
(checkLicences) && check ok "all licences present" || check fail "checkLicences with all licences"

# stageRoot: stub pkg makes a root with a loader; pw and kldxref log.
stub "$BIN" pkg 'while [ "$1" != -r ] || [ "$3" = FreeBSD-base ]; do shift; done; mkdir -p "$2/etc" "$2/boot"; echo efi > "$2/boot/loader.efi"; echo "$*" > "$2/pkg.log"'
stub "$BIN" kldxref 'echo "kldxref $*" >> "$LOG"'
stub "$BIN" pw 'echo "pw $*" >> "$LOG"'
LOG=$WORK/log
export LOG
root=$WORK/root
(stageRoot "$root") && check ok "stageRoot runs" || check fail "stageRoot"
expectIn "base packages installed" "$root/pkg.log" "$basePackages"
for f in etc/fstab etc/rc.conf boot/loader.conf boot/modules/cywfm.ko \
    "boot/firmware/brcmfmac43455-sdio.raspberrypi,5-model-b.bin" \
    usr/local/share/rpibt/firmware/BCM4345C0.hcd \
    etc/rc.d/rpi_modules usr/local/share/freebsd-rpi/boards.sh \
    usr/share/doc/freebsd-rpi/licences/README.md; do
	expectFile "root has $f" "$root/$f"
done
expectEq "rc script is executable, mode 555" 555 "$(stat -c %a "$root/etc/rc.d/rpi_modules" 2> /dev/null || stat -f %Lp "$root/etc/rc.d/rpi_modules")"
expectIn "rpi_modules enabled in rc.conf" "$root/etc/rc.conf" 'rpi_modules_enable="YES"'
expectIn "kldxref on the modules" "$LOG" "kldxref $root/boot/modules"
expectIn "freebsd user" "$LOG" "pw -R $root useradd freebsd -m -G wheel"

# stageBoot
efi=$WORK/efi
(stageBoot "$root" "$efi") && check ok "stageBoot runs" || check fail "stageBoot"
for f in $firmwareFiles overlays/mmc.dtbo overlays/disable-bt.dtbo u-boot.bin \
    RPI_EFI.fd bcm2712-rpi-5-b.dtb EFI/BOOT/bootaa64.efi config.txt licences/README.md; do
	expectFile "FAT has $f" "$efi/$f"
done
expectEq "Pi 5 device tree from the UEFI release" dtb5 "$(cat "$efi/bcm2712-rpi-5-b.dtb")"
expectEq "loader is bootaa64.efi" efi "$(cat "$efi/EFI/BOOT/bootaa64.efi")"
finish
