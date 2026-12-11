#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# scripts/lib/usbdevice.sh on fake staged trees.

# "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015
NAME=usbdevice
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/scripts/lib/common.sh"
. "$REPO/scripts/lib/usbdevice.sh"
fw=$WORK/fw
mkdir -p "$fw/overlays"
echo dwc2 > "$fw/overlays/dwc2.dtbo"

# fresh: new staged trees (root, FAT) with the stock config.txt and rc.conf.
fresh() {
	R=$WORK/root
	B=$WORK/efi
	rm -rf "$R" "$B"
	mkdir -p "$R/etc" "$R/boot" "$B/overlays"
	cp "$REPO/files/rc.conf" "$R/etc/rc.conf"
	cp "$REPO/files/loader.conf" "$R/boot/loader.conf"
	: > "$R/etc/ttys"
	cp "$REPO/files/config.txt" "$B/config.txt"
}

expectEq "template serial" 3 "$(usbDeviceTemplate serial)"
expectEq "template net" 1 "$(usbDeviceTemplate net)"
expectEq "template serialnet" 8 "$(usbDeviceTemplate serialnet)"
usbDeviceTemplate bogus && check fail "unknown template accepted" || check ok "unknown template refused"

fresh
cp -R "$R" "$WORK/r0"
cp "$B/config.txt" "$WORK/c0"
(usbDeviceStage "$R" "$B" off) && check ok "off runs" || check fail "off"
expectEq "off: config.txt unchanged" "$(cat "$WORK/c0")" "$(cat "$B/config.txt")"
expectEq "off: loader.conf unchanged" "$(cat "$WORK/r0/boot/loader.conf")" "$(cat "$R/boot/loader.conf")"
[ -s "$R/etc/ttys" ] && check fail "off: ttys written" || check ok "off: ttys untouched"
[ -e "$B/overlays/dwc2.dtbo" ] && check fail "off: overlay copied" || check ok "off: no overlay"

fresh
out=$( (usbDeviceStage "$R" "$B" bogus) 2>&1) || true
expectEq "unknown mode stops the build" "error: USB_DEVICE must be off, serial, net or serialnet: bogus" "$out"

# has FILE TEXT: yes or no.
has() { grep -qF -- "$2" "$1" && echo yes || echo no; }

for m in serial net serialnet; do
	fresh
	(usbDeviceStage "$R" "$B" "$m") && check ok "$m runs" || check fail "$m"
	expectIn "$m: overlay line" "$B/config.txt" "dtoverlay=dwc2,dr_mode=peripheral"
	expectFile "$m: overlay file" "$B/overlays/dwc2.dtbo"
	expectIn "$m: usb_template loaded" "$R/boot/loader.conf" 'usb_template_load="YES"'
	expectIn "$m: template number" "$R/boot/loader.conf" "hw.usb.template=\"$(usbDeviceTemplate "$m")\""
	got="$(has "$R/boot/loader.conf" umodem_load) $(has "$R/etc/ttys" ttyU0) $(has "$R/boot/loader.conf" if_cdce_load) $(has "$R/etc/rc.conf" ifconfig_ue0)"
	case $m in
	serial) expectEq "serial: umodem and getty only" "yes yes no no" "$got" ;;
	net) expectEq "net: cdce and ue0 only" "no no yes yes" "$got" ;;
	serialnet) expectEq "serialnet: all four" "yes yes yes yes" "$got" ;;
	esac
done

# The overlay sits in a [pi02] section and [all] follows it, so later lines are not Zero-only.
expectEq "overlay section is closed" "[pi02]
dtoverlay=dwc2,dr_mode=peripheral

[all]" "$(tail -4 "$B/config.txt")"
finish
