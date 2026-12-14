# SPDX-License-Identifier: BSD-2-Clause
#
# Build of the freebsd-rpi image; works with BSD and GNU make.
#   make fetch RELEASE=15.1      inputs into cache/15.1 (FreeBSD host)
#   make modules RELEASE=15.1    driver modules (FreeBSD arm64 host)
#   make image RELEASE=15.1      out/freebsd-rpi-15.1-1.img (FreeBSD, root)
#   make image ARCH=armv7        out/freebsd-rpi-armv7-15.1-1.img: 32-bit, Pi 2 Model B v1.1, no drivers (also fetch, vm-image)
#   make image USB_DEVICE=serial Zero 2 W USB device mode (serial|net|serialnet)
#   make image-lite RELEASE=15.1 out/freebsd-rpi-lite-15.1-1.img (FreeBSD, root)
#   make vm-image-lite RELEASE=15.1 lite build in the FreeBSD VM
#   make image-micro, vm-image-micro the micro image: lite without /rescue and ntpd, smallest download
#   make vm-image RELEASE=15.1   whole build in a FreeBSD VM (docker on Linux, native qemu on macOS arm64)
#   make vm-shell                root shell in that VM (VM_CMD=... runs one command)
#   make vm-clean                delete the VM disk and its cache (./vm)
#   make test                    host tests (any POSIX sh)
#   make packages RELEASE=15.1  driver packages built from the ports overlay (FreeBSD; Pi ports on aarch64, laptop ports on amd64)
#   make repo RELEASE=15.1      signed repository (SIGNING_KEY=file): out/pkg-repo-<arch>.tar.gz
#   make vm-packages RELEASE=15.1 packages and repo for the Pi in the FreeBSD VM (key: ~/.config/freebsd-rpi/pkg-signing.key)
#   make publish TAG=pkg-20261211 merge the archives, upload to the site release, start its deploy (by hand)
#   make release-images TAG=v15.1-1 attach out/freebsd-rpi-*.img.xz and SHA-256 files to the GitHub release (pre-release; by hand)
#   make ports DEST=dir         assemble the ports overlay (spagu/freebsd-ports at the commit of scripts/ports.conf)
#   make licences                licence texts and entries (STAGE=work/15.1: also staged files)
#   make lint                    shellcheck of every script

RELEASE ?= 15.1
BUILD ?= 1
ARCH ?= aarch64
USB_DEVICE ?= off
SCRIPTS = scripts/*.sh scripts/lib/*.sh scripts/vm/*.sh tests/run.sh tests/sh/*.sh files/rpi_boards.sh files/rpi_wifi.sh files/rc.d/rpi_modules files/rc.d/rpi_wifi files/rpi_keys.sh files/rc.d/rpi_keys files/lite/rc files/lite/console-login files/freebsd-rpi-update files/freebsd-rpi-check

help:
	@sed -n '3,22p' Makefile | sed 's/^# *//'

fetch:
	PKG_ARCH=$(ARCH) sh scripts/fetch.sh $(RELEASE)

modules:
	sh scripts/build-modules.sh $(RELEASE)

packages:
	sh scripts/build-packages.sh $(RELEASE)

repo:
	sh scripts/publish-repo.sh $(RELEASE)

image:
	PKG_ARCH=$(ARCH) USB_DEVICE=$(USB_DEVICE) sh scripts/build-image.sh $(RELEASE) $(BUILD)

image-lite:
	sh scripts/build-lite.sh $(RELEASE) $(BUILD)

image-micro:
	sh scripts/build-lite.sh $(RELEASE) $(BUILD) micro

all: fetch modules image

vm-image:
	PKG_ARCH=$(ARCH) USB_DEVICE=$(USB_DEVICE) sh scripts/vm/vm.sh build $(RELEASE) $(BUILD)

vm-image-lite:
	sh scripts/vm/vm.sh build $(RELEASE) $(BUILD) lite

vm-image-micro:
	sh scripts/vm/vm.sh build $(RELEASE) $(BUILD) micro

vm-packages:
	sh scripts/vm/vm.sh build $(RELEASE) $(BUILD) packages

vm-shell:
	sh scripts/vm/vm.sh shell $(VM_CMD)

ports:
	sh scripts/assemble-ports.sh $(DEST)

publish:
	sh scripts/publish-release.sh $(TAG)

release-images:
	sh scripts/release-images.sh $(TAG)

licences:
	sh scripts/check-licences.sh $(STAGE)

test:
	sh tests/run.sh

lint:
	shellcheck -x $(SCRIPTS)

# pkg sets schg on base files in work; rm cannot remove them until it is cleared.
clean:
	-chflags -R noschg work 2> /dev/null
	rm -rf work out

distclean: clean
	rm -rf cache

vm-clean:
	rm -rf vm

.PHONY: help fetch modules packages repo ports publish release-images vm-packages image image-lite image-micro vm-image vm-image-lite vm-image-micro vm-shell vm-clean all licences test lint clean distclean
