#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/freebsd-rpi-check with stub system commands: a working Zero 2 W, a
# board with faults and a board with nothing.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=check
. "$(dirname "$0")/lib.sh"
mktmp
tool=$REPO/files/freebsd-rpi-check

# The stubs read one file each from $S, the state of the faked board.
BIN=$WORK/bin
stub "$BIN" sysctl 'if [ "$1" = -n ]; then v=$(grep "^$2: " "$S/sysctl") || exit 1; echo "${v#*: }"; else grep "^$1" "$S/sysctl"; fi'
stub "$BIN" kldstat 'grep -qx "$3" "$S/kld"'
stub "$BIN" devinfo 'cat "$S/devinfo"'
stub "$BIN" ifconfig 'case $1 in -g) cat "$S/wlan" ;; -l) cat "$S/ether" ;; *) cat "$S/if.$1" ;; esac'
stub "$BIN" route 'cat "$S/route$3"'
stub "$BIN" ping '[ -e "$S/ping$1" ]'
stub "$BIN" gpioctl 'cat "$S/gpio"'
stub "$BIN" ngctl 'cat "$S/ngctl"'
stub "$BIN" dmesg 'cat "$S/dmesg"'
stub "$BIN" kenv 'echo "Raspberry Pi 5 Model B"'
stub "$BIN" uname 'case $1 in -r) echo 15.1-RELEASE ;; *) echo ${FAKE_ARCH:-aarch64} ;; esac'
PATH=$BIN:$PATH
export PATH S

# board NAME: an empty state directory, selected.
board() {
	S=$WORK/$1
	mkdir -p "$S/dev/led" "$S/efi/EFI/BOOT"
	for f in sysctl kld devinfo wlan ether route-inet route-inet6 gpio ngctl dmesg dmesg.boot log dev/sndstat; do : > "$S/$f"; done
}
run() { RPI_DEV=$S/dev RPI_LOG=$S/log RPI_EFI="$S/none $S/efi" RPI_LOADER=$S/loader.efi RPI_BOOTLOG=$S/dmesg.boot RPI_RPIBT=$S/rpibt sh "$tool" "$@" > "$S/out" 2>&1; }
# line STATUS FUNCTION NOTE: that line is in the output.
line() { expectIn "$2: $1" "$S/out" "$(printf '%-5s %-24s %s' "$1" "$2" "$3")"; }

board good
printf '%s\n' 'hw.fdt.model: Raspberry Pi Zero 2 W Rev 1.0' 'hw.ncpu: 4' 'hw.model: ARM Cortex-A53 r0p4' 'hw.realmem: 469762048' \
    'hw.rpitemp.temperature: 48.4C' 'dev.cpu.0.freq_levels: 1000/-1 600/-1' 'dev.rpipower.0.%desc: Raspberry Pi power domains' \
    'dev.rpipower.0.throttled.now.under_voltage: 0' > "$S/sysctl"
printf '%s\n' cywfm ng_h4 rp1fan rpirng rpiwdog bcm2835_i2s > "$S/kld"
printf '%s\n' 'nexus0' '  bcmrng0' '  bcmwd0' '  uart0' '  spibus0' '  iicbus0' '  pwmbus0' '  usbus0' '  rpiclk0' '  hmt0' '  efirtc0' '  nvme0' > "$S/devinfo"
echo wlan0 > "$S/wlan"
echo 'lo0 genet0' > "$S/ether"
printf '\tssid Home channel 1 (2412 MHz 11g)\n\tregdomain ETSI country GB\n\tstatus: associated\n' > "$S/if.wlan0"
printf '\tstatus: active\n' > "$S/if.genet0"
printf '    gateway: 192.0.2.1\n' > "$S/route-inet"
printf '    gateway: fe80::1%%wlan0\n' > "$S/route-inet6"
: > "$S/ping-4"
: > "$S/ping-6"
printf 'pin 00:\t1\npin 01:\t0\n' > "$S/gpio"
echo '  Name: ubt0hci  Type: hci  ID: 1' > "$S/ngctl"
echo 'fb0: 656x416(656x416@0,0) 32bpp' > "$S/dmesg"
echo 'mmcsd0: 32GB <SDHC SS32G 8.0 SN 1 MFG 08/2015 by 3 SD> at mmc0 50.0MHz/4bit/65535-block' >> "$S/dmesg"
echo 'pcm0: <VCHIQ audio> on vchiq0 (play)' > "$S/dev/sndstat"
: > "$S/dev/led/ACT"
echo "loader 3.0" > "$S/loader.efi"
echo "loader 3.0" > "$S/efi/EFI/BOOT/bootaa64.efi"
run && check ok "status 0 without a FAIL" || check fail "status: $(cat "$S/out")"
expectIn "board and release" "$S/out" "Raspberry Pi Zero 2 W Rev 1.0, FreeBSD 15.1-RELEASE aarch64"
expectIn "processor and memory" "$S/out" "4 x ARM Cortex-A53 r0p4, 448 MB"
line ok "Wi-Fi 2.4 GHz" "wlan0, channel 1 country GB"
line ok Bluetooth "HCI node present"
line look Sound "pcm0"
line look Fan "rp1fan loaded"
line ok "SoC temperature" 48.4C
line ok "CPU frequency" "1000 600 MHz"
line ok "Random number generator" "bcmrng0"
line ok Ethernet "genet0, link up"
line ok IPv4 "router answers"
line ok IPv6 "router answers"
line ok GPIO "2 pins"
line look LEDs ACT
line ok "SD card" "32GB, 50.0MHz"
line ok USB usbus0
line look "HDMI console" "fb0: 656x416"
line ok "Real-time clock" efirtc0
line look "USB touch screen" hmt0
line ok "Under-voltage flags" none
line ok Programs "no crash"
line ok "Boot loader" "$S/efi/EFI/BOOT/bootaa64.efi is $S/loader.efi"
expectIn "count of failures" "$S/out" "0 FAIL"
printf '\tssid Home channel 36 (5180 MHz 11a)\n\tstatus: associated\n' > "$S/if.wlan0"
run
line ok "Wi-Fi 5 GHz" "wlan0, channel 36"

board bad
printf '%s\n' 'hw.ncpu: 4' 'hw.model: ARM' 'hw.physmem: 1073741824' 'dev.cpu.0.temperature: 120.0C' 'dev.rpipower.0.throttled.since_boot.under_voltage: 1' > "$S/sysctl"
echo cywfm > "$S/kld"
echo wlan0 > "$S/wlan"
printf '\tstatus: no carrier\n' > "$S/if.wlan0"
echo 'ue0' > "$S/ether"
printf '\tstatus: no carrier\n' > "$S/if.ue0"
printf '    gateway: 192.0.2.1\n' > "$S/route-inet"
printf 'VT(efifb): resolution 1920x1080\n' > "$S/dmesg"
printf 'mmcsd0: 2GB <SD SU02G> at mmc0 25.0MHz/4bit/65535-block\nmmcsd0: Error indicated: 1 Timeout\n' >> "$S/dmesg"
echo 'pid 12 (pkg), jid 0, uid 0: exited on signal 11 (core dumped)' > "$S/log"
run && check fail "status 1 with a FAIL" || check ok "status 1 with a FAIL"
expectIn "Pi 5: model from SMBIOS" "$S/out" "Raspberry Pi 5 Model B, FreeBSD"
line look Wi-Fi "wlan0 not connected"
line FAIL "SoC temperature" 120.0C
line none "CPU frequency" "rpifreq not loaded"
line none GPIO "rp1gpio not loaded"
line none UART "rp1uart not loaded"
line FAIL USB "not found"
line look Ethernet "ue0, no link"
line FAIL IPv4 "router does not answer"
line none IPv6 "no default route"
line FAIL "SD card" "errors in dmesg: 2GB, 25.0MHz"
line FAIL "Under-voltage flags" "the supply is or was too weak"
line look "HDMI console" "vt(efifb): resolution 1920x1080"
line FAIL Programs "1 crashed"
line none "Boot loader" "no $S/loader.efi"
echo "loader 3.0" > "$S/loader.efi"
echo "loader 1.1" > "$S/efi/EFI/BOOT/bootaa64.efi"
run
line look "Boot loader" "$S/efi/EFI/BOOT/bootaa64.efi differs from $S/loader.efi: freebsd-rpi-update -b"
grep -q '^FAIL  *Boot loader' "$S/out" && check fail "an old loader is a FAIL" || check ok "an old loader is not a FAIL"
mv "$S/efi/EFI/BOOT/bootaa64.efi" "$S/efi/EFI/BOOT/bootarm.efi"
run
line none "Boot loader" "no EFI/BOOT/bootaa64.efi in $S/none $S/efi"
export FAKE_ARCH=armv7
run
line look "Boot loader" "$S/efi/EFI/BOOT/bootarm.efi differs"
FAKE_ARCH=riscv64
run
line none "Boot loader" "no loader name for riscv64"
unset FAKE_ARCH

board empty
echo ng_h4 > "$S/kld"
run
line none Wi-Fi "cywfm not loaded"
line look Bluetooth "ng_h4 loaded, radio not started"
line none "SoC temperature" "rpitemp not loaded"
line none Ethernet -
line none "SD card" -
line none "HDMI console" -
line look Bluetooth "ng_h4 loaded, radio not started: no $S/rpibt"
: > "$S/rpibt"
run
line look Bluetooth "ng_h4 loaded, radio not started: set rpibt_* in rc.conf, service rpibt start"
# After a long uptime the boot lines have left the buffer: the saved boot log answers.
printf 'mmcsd0: 32GB <SDHC> at mmc0 50.0MHz/4bit/65535-block\nVT(efifb): resolution 1920x1080\n' > "$S/dmesg.boot"
run
line ok "SD card" "32GB, 50.0MHz"
line look "HDMI console" "vt(efifb): resolution 1920x1080"
printf 'mmcsd0: Error indicated: 1 Timeout\n' > "$S/dmesg"
run
line FAIL "SD card" "errors in dmesg: 32GB, 50.0MHz"
: > "$S/dmesg.boot"; : > "$S/dmesg"
echo 'hw.rpitemp.temperature: invalid' > "$S/sysctl"
printf 'cywfm\n' > "$S/kld"
run
line look Wi-Fi "cywfm loaded, no wlan interface"
line none Bluetooth "ng_h4 not loaded"
line FAIL "SoC temperature" invalid
# A Pi 5 module that is loaded must answer: a value is ok, nothing is a FAIL.
printf '%s\n' cywfm rpifreq rp1gpio rp1uart > "$S/kld"
printf '%s\n' 'dev.cpu.0.freq_levels: 2400/-1 1500/-1' > "$S/sysctl"
printf 'pin 00:\t1\n' > "$S/gpio"
echo '  uart0' > "$S/devinfo"
run
line ok "CPU frequency" "2400 1500 MHz"
line ok GPIO "1 pins"
line ok UART uart0
: > "$S/sysctl"; : > "$S/gpio"; : > "$S/devinfo"
run
line FAIL "CPU frequency" "rpifreq loaded, no value"
line FAIL GPIO "rp1gpio loaded, no value"
line FAIL UART "rp1uart loaded, no value"
# Other boards have no such modules: missing is a FAIL there.
printf '%s\n' 'hw.fdt.model: Raspberry Pi 4 Model B' > "$S/sysctl"
: > "$S/kld"
run
line FAIL "CPU frequency" "not found"
line FAIL GPIO "not found"
line FAIL UART "not found"
run extra && st=0 || st=$?
expectEq "an argument is a usage error" "2 usage: freebsd-rpi-check" "$st $(cat "$S/out")"
finish
