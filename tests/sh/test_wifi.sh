#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/rpi_wifi.sh (wifi.conf to wpa_supplicant.conf) and the rc script
# files/rc.d/rpi_wifi with a fake rc.subr.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=wifi
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/files/rpi_wifi.sh"
BIN=$WORK/bin
c=$WORK/wifi.conf
o=$WORK/wpa.conf

# wifiValue
printf '# comment\n#ssid=Commented\nssid=Home Net\npassword=p$a "ss" `x` \\ word\ncountry=PL\n' > "$c"
expectEq "value with a space" "Home Net" "$(wifiValue "$c" ssid)"
expectEq "password taken as written, no expansion" 'p$a "ss" `x` \ word' "$(wifiValue "$c" password)"
expectEq "missing key" "" "$(wifiValue "$c" nothing)"
expectEq "missing file" "" "$(wifiValue "$WORK/none" ssid)"
printf 'ssid=First\nssid="Quoted Net"\r\npassword=secret12\r\n' > "$c"
expectEq "last line wins, quotes and CR dropped" "Quoted Net" "$(wifiValue "$c" ssid)"
expectEq "CR dropped (file from Windows)" "secret12" "$(wifiValue "$c" password)"
printf 'ssid=NoNewline' > "$c"
expectEq "last line without a newline" "NoNewline" "$(wifiValue "$c" ssid)"

# wifiCountry
x=$WORK/regdomain.xml
printf '<country id="DE">\n</country>\n<country id="PL">\n  <isocc>616</isocc>\n' > "$x"
printf 'ssid=Home\ncountry=PL\n' > "$c"
expectEq "country for ifconfig" "country PL" "$(wifiCountry "$c" "$x")"
expectEq "no regulatory database: no country" "" "$(wifiCountry "$c" "$WORK/none")"
for code in XX pl POL 'P"' ''; do
	printf 'ssid=Home\ncountry=%s\n' "$code" > "$c"
	expectEq "country '$code' is left out" "" "$(wifiCountry "$c" "$x")"
done

# wifiWrite
printf 'ssid=Home Net\npassword=correct horse\ncountry=PL\n' > "$c"
wifiWrite "$c" "$o" && check ok "wifiWrite with ssid and password" || check fail "wifiWrite"
expectEq "wpa_supplicant.conf" 'country=PL
network={
	ssid="Home Net"
	psk="correct horse"
}' "$(cat "$o")"
expectEq "written for root only" 600 "$(stat -c %a "$o" 2> /dev/null || stat -f %Lp "$o")"
printf 'ssid=Cafe\npassword=\n' > "$c"
wifiWrite "$c" "$o"
expectEq "open network" 'network={
	ssid="Cafe"
	key_mgmt=NONE
}' "$(cat "$o")"
rm -f "$o"
out=$(wifiWrite "$REPO/files/wifi.conf" "$o" 2>&1) && st=0 || st=$?
expectEq "the template sets nothing up" "1 " "$st $out"
[ ! -e "$o" ] && check ok "nothing written without an ssid" || check fail "file written without an ssid"
printf 'ssid=Home\npassword=short\n' > "$c"
out=$(wifiWrite "$c" "$o" 2>&1) && st=0 || st=$?
expectEq "short password refused" "1 wifi.conf: the password must have 8 to 63 characters, Wi-Fi not set up" "$st $out"
[ ! -e "$o" ] && check ok "nothing written for a bad password" || check fail "file written for a bad password"
expectIn "template names the three keys" "$REPO/files/wifi.conf" "#password="

# rc script: a fake rc.subr runs start_cmd; paths point into WORK.
printf '%s\n' 'load_rc_config() { :; }' \
    'run_rc_command() { eval "$start_cmd"; }' > "$WORK/rc.subr"
sed -e "s#/etc/rc.subr#$WORK/rc.subr#" -e "s#/usr/local/share/freebsd-rpi/wifi.sh#$REPO/files/rpi_wifi.sh#" \
    "$REPO/files/rc.d/rpi_wifi" > "$WORK/rpi_wifi"
printf 'ssid=Home\npassword=correct horse\n' > "$c"
mkdir -p "$WORK/etc"
out=$(PATH=$BIN:$PATH rpi_wifi_file=$c rpi_wifi_etc=$WORK/etc sh "$WORK/rpi_wifi" start 2>&1)
expectEq "rc script reports" "rpi_wifi: Wi-Fi set up from $c" "$out"
expectIn "rc script writes wpa_supplicant.conf" "$WORK/etc/wpa_supplicant.conf" 'psk="correct horse"'
expectEq "rc script gives netif wlan0 on cywfm0" 'wlans_cywfm0="wlan0"
ifconfig_wlan0="WPA DHCP"' "$(cat "$WORK/etc/rc.conf.d/network")"
echo 'ifconfig_wlan0="WPA inet 10.0.0.2/24"' > "$WORK/etc/rc.conf.d/network"
PATH=$BIN:$PATH rpi_wifi_file=$c rpi_wifi_etc=$WORK/etc sh "$WORK/rpi_wifi" start > /dev/null 2>&1
expectEq "a line set by hand stays, the missing one is added" 'ifconfig_wlan0="WPA inet 10.0.0.2/24"
wlans_cywfm0="wlan0"' "$(cat "$WORK/etc/rc.conf.d/network")"
grep -v '^[[:space:]]*#' "$REPO/files/rc.d/rpi_wifi" | grep -q sysrc && check fail "rc script calls sysrc" || check ok "rc script does not need sysrc"
rm "$WORK/etc/rc.conf.d/network"
printf 'ssid=Home\npassword=correct horse\ncountry=PL\n' > "$c"
PATH=$BIN:$PATH rpi_wifi_file=$c rpi_wifi_etc=$WORK/etc rpi_wifi_regdomains=$x sh "$WORK/rpi_wifi" start > /dev/null 2>&1
expectIn "rc script gives netif the country" "$WORK/etc/rc.conf.d/network" 'create_args_wlan0="country PL"'
rm -rf "${WORK:?}/etc"
out=$(PATH=$BIN:$PATH rpi_wifi_file=$REPO/files/wifi.conf rpi_wifi_etc=$WORK/etc sh "$WORK/rpi_wifi" start 2>&1) && st=0 || st=$?
expectEq "rc script without an ssid: quiet, status 0" "0 " "$st $out"
[ ! -e "$WORK/etc" ] && check ok "rc script without an ssid touches nothing" || check fail "rc script touched files"
expectIn "rc script runs before netif" "$REPO/files/rc.d/rpi_wifi" "# BEFORE: netif"
expectIn "rc script runs after the modules" "$REPO/files/rc.d/rpi_wifi" "# REQUIRE: FILESYSTEMS rpi_modules"
expectIn "enabled in the image" "$REPO/files/rc.conf" 'rpi_wifi_enable="YES"'
finish
