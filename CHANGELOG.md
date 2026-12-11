# Changelog

All notable changes. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- README with the design of one image for the Pi 3 B, Pi 4, Pi 400, Zero 2 W and Pi 5; backlog.
- Licence rule: every third-party file in the repository and the image comes with its description and full licence text (`licences/`), copied to the FAT partition and to `/usr/share/doc/freebsd-rpi/licences/`.
- Pi 5 firmware honours the `[pi5]` section of `config.txt` (owner, on the test Pi 5).
- Release plan: package repository and image for FreeBSD 15.1, then 15.2, then 16.0; modules per minor release (`kmods_<minor>`), userland per major ABI.
