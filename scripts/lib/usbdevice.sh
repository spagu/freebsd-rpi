# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Option of the image: USB device mode of the Zero 2 W data port.  Sourced
# by stage.sh, never run.  Uses the caller's variables dir and repo.
#
# USB_DEVICE (environment, default off):
#   off        host mode, as the stock image
#   serial     serial console on /dev/ttyU0 of the Zero 2 W (usb_template 3)
#   net        CDC Ethernet, interface ue0 (usb_template 1)
#   serialnet  both (usb_template 8)
# Template numbers: enum in sys/dev/usb/usb_ioctl.h of FreeBSD 15.1.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

# usbDeviceTemplate MODE: the hw.usb.template value of MODE; non-zero for an
# unknown mode.
usbDeviceTemplate() {
	case $1 in
	serial) echo 3 ;;
	net) echo 1 ;;
	serialnet) echo 8 ;;
	*) return 1 ;;
	esac
}

# usbDeviceStage ROOT BOOT MODE: apply MODE to the staged trees; off is a no-op.
usbDeviceStage() {
	[ "$3" = off ] && return 0
	tpl=$(usbDeviceTemplate "$3") || die "USB_DEVICE must be off, serial, net or serialnet: $3"
	# The overlay is firmware-applied on the Zero 2 W only ([pi02]).
	install -m 0644 "$fw/overlays/dwc2.dtbo" "$2/overlays/dwc2.dtbo"
	printf '\n[pi02]\ndtoverlay=dwc2,dr_mode=peripheral\n\n[all]\n' >> "$2/config.txt"
	cat >> "$1/boot/loader.conf" <<EOT

# USB device mode ($3): templates need usb_template before the bus attaches.
usb_template_load="YES"
hw.usb.template="$tpl"
EOT
	case $3 in
	serial | serialnet) echo 'umodem_load="YES"' >> "$1/boot/loader.conf" ;;
	esac
	case $3 in
	net | serialnet)
		echo 'if_cdce_load="YES"' >> "$1/boot/loader.conf"
		echo 'ifconfig_ue0="inet 192.168.7.2 netmask 255.255.255.0"' >> "$1/etc/rc.conf"
		;;
	esac
	case $3 in
	serial | serialnet)
		printf 'ttyU0\t"/usr/libexec/getty 3wire"\tvt100\ton\n' >> "$1/etc/ttys"
		;;
	esac
}
