# SPDX-License-Identifier: BSD-2-Clause
#
# Build of the freebsd-rpi image; works with BSD and GNU make.
#   make fetch RELEASE=15.1      inputs into cache/15.1 (FreeBSD host)
#   make modules RELEASE=15.1    driver modules (FreeBSD arm64 host)
#   make image RELEASE=15.1      out/freebsd-rpi-15.1-1.img (FreeBSD, root)
#   make image USB_DEVICE=serial Zero 2 W USB device mode (serial|net|serialnet)
#   make image-lite RELEASE=15.1 out/freebsd-rpi-lite-15.1-1.img (FreeBSD, root)
#   make vm-image-lite RELEASE=15.1 lite build in the FreeBSD VM
#   make vm-image RELEASE=15.1   whole build in a FreeBSD VM (docker on Linux, native qemu on macOS arm64)
#   make vm-shell                root shell in that VM (VM_CMD=... runs one command)
#   make vm-clean                delete the VM disk and its cache (./vm)
#   make test                    host tests (any POSIX sh)
#   make packages RELEASE=15.1  one pkg per driver repository (after modules)
#   make repo RELEASE=15.1      signed repository tree in out/site (SIGNING_KEY=file)
#   make licences                licence texts and entries (STAGE=work/15.1: also staged files)
#   make lint                    shellcheck of every script

RELEASE ?= 15.1
BUILD ?= 1
USB_DEVICE ?= off
SCRIPTS = scripts/*.sh scripts/lib/*.sh scripts/vm/*.sh tests/run.sh tests/sh/*.sh files/rpi_boards.sh files/rc.d/rpi_modules files/lite/rc files/freebsd-rpi-update

help:
	@sed -n '3,17p' Makefile | sed 's/^# *//'

fetch:
	sh scripts/fetch.sh $(RELEASE)

modules:
	sh scripts/build-modules.sh $(RELEASE)

packages:
	sh scripts/build-packages.sh $(RELEASE)

repo:
	sh scripts/publish-repo.sh $(RELEASE)

image:
	USB_DEVICE=$(USB_DEVICE) sh scripts/build-image.sh $(RELEASE) $(BUILD)

image-lite:
	sh scripts/build-lite.sh $(RELEASE) $(BUILD)

all: fetch modules image

vm-image:
	USB_DEVICE=$(USB_DEVICE) sh scripts/vm/vm.sh build $(RELEASE) $(BUILD)

vm-image-lite:
	sh scripts/vm/vm.sh build $(RELEASE) $(BUILD) lite

vm-shell:
	sh scripts/vm/vm.sh shell $(VM_CMD)

licences:
	sh scripts/check-licences.sh $(STAGE)

test:
	sh tests/run.sh

lint:
	shellcheck -x $(SCRIPTS)

clean:
	rm -rf work out

distclean: clean
	rm -rf cache

vm-clean:
	rm -rf vm

.PHONY: help fetch modules packages repo image image-lite vm-image vm-image-lite vm-shell vm-clean all licences test lint clean distclean
