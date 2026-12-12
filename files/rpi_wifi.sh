# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Wi-Fi settings from the plain file wifi.conf on the FAT partition, so a
# board without Ethernet (Zero 2 W) joins a network at its first boot.
# Sourced by /etc/rc.d/rpi_wifi (full image) and /etc/rc (lite and micro);
# installed as /usr/local/share/freebsd-rpi/wifi.sh.  Only sh builtins.

# wifiValue FILE KEY: the text after "KEY=" on the last such line of FILE,
# as it is written: no shell expansion, so a password may hold any character.
# A carriage return at the end of the line (a file saved on Windows) and one
# pair of double quotes around the value are dropped.  Lines starting with #
# are comments.  Prints nothing for a missing file or key.
wifiValue() {
	[ -r "$1" ] || return 0
	wvCr=$(printf '\r')
	wvValue=
	while IFS= read -r wvLine || [ -n "$wvLine" ]; do
		wvLine=${wvLine%"$wvCr"}
		case $wvLine in
		"$2="*) wvValue=${wvLine#"$2="} ;;
		esac
	done < "$1"
	case $wvValue in
	\"*\") wvValue=${wvValue#\"} wvValue=${wvValue%\"} ;;
	esac
	printf '%s' "$wvValue"
}

# wifiWrite FILE DEST: wpa_supplicant.conf(5) in DEST (mode 0600) from the
# keys ssid, password and country of FILE.  An empty password is an open
# network.  Status 1, and nothing written, when FILE names no ssid or the
# password is not 8 to 63 characters (WPA allows nothing else).
wifiWrite() {
	wwSsid=$(wifiValue "$1" ssid)
	wwPassword=$(wifiValue "$1" password)
	wwCountry=$(wifiValue "$1" country)
	[ -n "$wwSsid" ] || return 1
	if [ -n "$wwPassword" ] && { [ "${#wwPassword}" -lt 8 ] || [ "${#wwPassword}" -gt 63 ]; }; then
		echo "wifi.conf: the password must have 8 to 63 characters, Wi-Fi not set up" >&2
		return 1
	fi
	(
		umask 077
		{
			[ -z "$wwCountry" ] || printf 'country=%s\n' "$wwCountry"
			printf 'network={\n\tssid="%s"\n' "$wwSsid"
			if [ -n "$wwPassword" ]; then
				printf '\tpsk="%s"\n' "$wwPassword"
			else
				printf '\tkey_mgmt=NONE\n'
			fi
			printf '}\n'
		} > "$2"
	)
}
