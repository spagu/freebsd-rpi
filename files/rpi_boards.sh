# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# Board detection and driver module sets of the image.  Sourced by
# /etc/rc.d/rpi_modules and by the host tests, never run.  Installed as
# /usr/local/share/freebsd-rpi/boards.sh.  Needs sysctl, kenv and kldload.

# boardModel: the board model string: the device tree model (Pi 2 v1.2, Pi 3 B,
# Pi 4, Pi 400, Zero 2 W), else the SMBIOS product of the UEFI/ACPI boot (Pi 5).
boardModel() {
	boardRaw=$(sysctl -n hw.fdt.model 2> /dev/null) || boardRaw=
	[ -n "$boardRaw" ] || boardRaw=$(kenv -q smbios.system.product 2> /dev/null) || boardRaw=
	printf '%s\n' "$boardRaw"
}

# boardId MODEL: pi5, pi4, pi400, zero2w, pi3 or pi2; status 1 for any other
# model.  pi2 is the Pi 2 Model B v1.2 only (BCM2837, 64-bit); the v1.1 has a
# 32-bit processor and cannot run this image.
boardId() {
	case $1 in
	"Raspberry Pi 5 Model B"*) echo pi5 ;;
	"Raspberry Pi 4 Model B"*) echo pi4 ;;
	"Raspberry Pi 400"*) echo pi400 ;;
	"Raspberry Pi Zero 2 W"*) echo zero2w ;;
	"Raspberry Pi 3 Model B"*) echo pi3 ;;
	# "rev" as in the device tree file on the card, "Rev" as the firmware writes it.
	"Raspberry Pi 2 Model B Rev 1.2"* | "Raspberry Pi 2 Model B rev 1.2"*) echo pi2 ;;
	*) return 1 ;;
	esac
}

# Board ids that are detected but were never booted by the authors; modulesRun says so.
boardsExperimental="pi2"

# boardModules ID: the module set of a board id, in load order; status 1
# for an unknown id.  The pieces are shared, so a driver is named once.
boardModules() {
	setWifi=cywfm
	setBt=ng_h4
	setSensors="rpitemp rpipower"
	setSound="vchiq bcm2835_audio"
	setRp1="rp1 rp1eth rp1gpio rp1iic rp1pwm rp1spi rp1uart rp1fan"
	case $1 in
	pi5) echo "$setWifi rpi5bt $setRp1 rpitemp rpifreq rpiwdog rpirng rpigio" ;;
	pi4 | pi400) echo "$setWifi $setBt $setSound $setSensors" ;;
	zero2w) echo "$setWifi $setBt $setSensors" ;;
	pi3) echo "$setWifi $setBt $setSound $setSensors" ;;
	pi2) echo "$setSound $setSensors" ;;
	*) return 1 ;;
	esac
}

# modulesAdjust LIST ADD SKIP: LIST plus ADD, without duplicates and
# without the names in SKIP (the rc.conf knobs).
modulesAdjust() {
	adjusted=
	# shellcheck disable=SC2086 # one word per module name
	for adjName in $1 $2; do
		case " $adjusted " in *" $adjName "*) continue ;; esac
		case " $3 " in *" $adjName "*) continue ;; esac
		adjusted="$adjusted $adjName"
	done
	printf '%s\n' "${adjusted# }"
}

# modulesLoad LIST: kldload -n each module and report; status 1 when a
# module did not load (a missing file, a failing attach).
modulesLoad() {
	loadedList="" failedList=""
	for loadName in $1; do
		if kldload -n "$loadName" > /dev/null 2>&1; then
			loadedList="$loadedList $loadName"
		else
			failedList="$failedList $loadName"
		fi
	done
	[ -z "$loadedList" ] || echo "rpi_modules: loaded:$loadedList"
	[ -z "$failedList" ] && return 0
	echo "rpi_modules: not loaded:$failedList" >&2
	return 1
}

# modulesRun ADD SKIP: find the board and load its modules.  An unknown
# board is not an error: nothing is loaded and the reason is printed.
modulesRun() {
	runModel=$(boardModel)
	if ! runId=$(boardId "$runModel"); then
		echo "rpi_modules: board '${runModel:-unknown}' not recognised, no modules loaded"
		return 0
	fi
	runNote=
	case " $boardsExperimental " in *" $runId "*) runNote=", experimental: not yet booted by the authors" ;; esac
	echo "rpi_modules: $runId ($runModel)$runNote"
	modulesLoad "$(modulesAdjust "$(boardModules "$runId")" "$1" "$2")"
}
