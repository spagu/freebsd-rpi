# SPDX-License-Identifier: BSD-2-Clause
#
# Build of the freebsd-rpi image; works with BSD and GNU make.
#   make fetch RELEASE=15.1      inputs into cache/15.1 (FreeBSD host)
#   make modules RELEASE=15.1    driver modules (FreeBSD arm64 host)
#   make image RELEASE=15.1      out/freebsd-rpi-15.1-1.img (FreeBSD, root)
#   make image USB_DEVICE=serial Zero 2 W USB device mode (serial|net|serialnet)
#   make test                    host tests (any POSIX sh)
#   make lint                    shellcheck of every script

RELEASE ?= 15.1
BUILD ?= 1
USB_DEVICE ?= off
SCRIPTS = scripts/*.sh scripts/lib/*.sh tests/run.sh tests/sh/*.sh

help:
	@sed -n '3,9p' Makefile | sed 's/^# *//'

fetch:
	sh scripts/fetch.sh $(RELEASE)

modules:
	sh scripts/build-modules.sh $(RELEASE)

image:
	USB_DEVICE=$(USB_DEVICE) sh scripts/build-image.sh $(RELEASE) $(BUILD)

all: fetch modules image

test:
	sh tests/run.sh

lint:
	shellcheck -x $(SCRIPTS)

clean:
	rm -rf work out

distclean: clean
	rm -rf cache

.PHONY: help fetch modules image all test lint clean distclean
