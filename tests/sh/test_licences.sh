#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/licences.sh and scripts/check-licences.sh: the licence texts
# of the repository, a fake licences tree, and a fake staging tree built
# from the file lists of components.conf.

# "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015
NAME=licences
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/components.conf"
. "$REPO/scripts/lib/licences.sh"

# run ARGS...: check-licences.sh of the repository; output and status.
run() { out=$(sh "$REPO/scripts/check-licences.sh" "$@" 2>&1) && status=0 || status=$?; }

# The repository itself meets the rule.
run
expectEq "repository licences pass" "0 ==> licences: ok" "$status $out"
for lc in $licenceComponents; do
	(hasLicenceText "$REPO/licences/$lc") && check ok "text for $lc" || check fail "no text for $lc"
	expectIn "README section for $lc" "$REPO/licences/README.md" "licences/$lc/"
	expectIn "manifest uses $lc" "$REPO/licences/manifest" " $lc"
done
expectEq "freebsd-rpi text is the repository LICENSE" "$(cat "$REPO/LICENSE")" "$(cat "$REPO/licences/freebsd-rpi/LICENCE")"
run a b
expectEq "two arguments refused" 1 "$status"
run "$WORK/none"
expectEq "missing staging directory" "error: no staging directory: $WORK/none" "$out"

# checkLicences against a fake repository.
repo=$WORK/repo
mkdir -p "$repo/licences"
cp "$REPO/licences/manifest" "$repo/licences/manifest"
out=$( (checkLicences) 2>&1) || true
expectEq "no text stops" "error: no licence text: licences/freebsd/LICENCE" "$out"
mkdir -p "$repo/licences/freebsd"
: > "$repo/licences/freebsd/LICENCE"
out=$( (checkLicences) 2>&1) || true
expectEq "empty text stops" "error: no licence text: licences/freebsd/LICENCE" "$out"
for lc in $licenceComponents; do
	mkdir -p "$repo/licences/$lc"
	echo text > "$repo/licences/$lc/LICENCE.part"
done
out=$( (checkLicences) 2>&1) || true
expectEq "no README entry stops" "error: no entry for freebsd in licences/README.md" "$out"
for lc in $licenceComponents; do echo "## licences/$lc/" >> "$repo/licences/README.md"; done
(checkLicences) && check ok "LICENCE.<part> texts and entries pass" || check fail "checkLicences"
mkdir -p "$repo/licences/stray"
out=$( (checkLicences) 2>&1) || true
expectEq "stray directory stops" "error: licences/stray is not in licenceComponents" "$out"
rmdir "$repo/licences/stray"
mkdir -p "$WORK/empty/licences"
(repo=$WORK/empty licenceComponents="" checkLicences) && check ok "no components, no directories" ||
    check fail "checkLicences on an empty tree"

# componentOf: first match wins, comments skipped, unknown path empty.
expectEq "config.txt is ours" freebsd-rpi "$(componentOf efi/config.txt)"
expectEq "armstub before the rest" rpi-armstub "$(componentOf efi/armstub8-gic.bin)"
expectEq "Pi 5 tree from UEFI" rpi5-uefi "$(componentOf efi/bcm2712-rpi-5-b.dtb)"
expectEq "Pi 4 tree from firmware" rpi-firmware "$(componentOf efi/bcm2711-rpi-4-b.dtb)"
expectEq "Wi-Fi file" wifi-firmware "$(componentOf "root/boot/firmware/brcmfmac43455-sdio.raspberrypi,5-model-b.bin")"
expectEq "unknown file" "" "$(componentOf efi/stray.bin)"

# checkStaged: a staging tree as build-image.sh makes it.
stage=$WORK/stage
mkdir -p "$stage/efi/overlays" "$stage/efi/EFI/BOOT" "$stage/efi/licences/freebsd" \
    "$stage/root/boot/modules" "$stage/root/boot/firmware" \
    "$stage/root/usr/local/share/rpibt/firmware" "$stage/root/etc"
for f in $firmwareFiles config.txt u-boot.bin RPI_EFI.fd bcm2712-rpi-5-b.dtb EFI/BOOT/bootaa64.efi; do
	echo x > "$stage/efi/$f"
done
for f in $firmwareOverlays; do echo x > "$stage/efi/overlays/$f"; done
echo x > "$stage/efi/licences/freebsd/LICENCE"
echo x > "$stage/root/boot/modules/cywfm.ko"
echo x > "$stage/root/boot/modules/linker.hints"
echo x > "$stage/root/boot/firmware/brcmfmac43436s-sdio.raspberrypi,model-zero-2-w.txt"
echo x > "$stage/root/usr/local/share/rpibt/firmware/BCM4345C0.hcd"
echo x > "$stage/root/etc/rc.conf"
(checkStaged "$stage") && check ok "full staging tree passes" || check fail "checkStaged on a full tree"
repo=$REPO
run "$stage"
expectEq "check-licences.sh STAGE passes" 0 "$status"
echo x > "$stage/efi/stray.bin"
echo x > "$stage/efi/overlays/../kernel8.img"
run "$stage"
expectEq "stray files fail" 1 "$status"
case $out in
*"no licence entry for efi/kernel8.img"*"no licence entry for efi/stray.bin"*"files without a licence entry"*)
	check ok "every stray file listed" ;;
*) check fail "stray listing: $out" ;;
esac
rm -rf "${stage:?}/root"
rm -f "$stage/efi/stray.bin" "$stage/efi/kernel8.img"
(checkStaged "$stage") && check ok "missing root directories skipped" || check fail "checkStaged without root"
finish
