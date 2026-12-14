# Building the image

How the image of one FreeBSD release is built, step by step, and where every file in it comes from. The scripts pass their host tests. Images are built in a FreeBSD arm64 VM ([Build on Linux or macOS with a FreeBSD VM](#build-on-linux-or-macos-with-a-freebsd-vm)). The full 15.1 image (build 9) boots on a Zero 2 W: it joins Wi-Fi from `wifi.conf`, grows the root to the card, loads all 26 modules at 1.0.0 and `freebsd-rpi-check` reports no FAIL **[M]**. The other images are not tested on a board **[U]**; the armv7 image has never been booted.

## Overview

```
scripts/fetch.sh RELEASE           cache/RELEASE/   inputs: packages, boot files, UEFI
scripts/build-modules.sh RELEASE   cache/RELEASE/   driver modules and their firmware
scripts/build-image.sh RELEASE N   out/             freebsd-rpi-RELEASE-N.img + .sha256
```

`RELEASE` is one of `15.1`, `15.2`, `16.0` (the table in [scripts/lib/release.sh](../scripts/lib/release.sh)). The same scripts build every release; nothing is copied per release.

The same steps through make:

```sh
make fetch RELEASE=15.1
make modules RELEASE=15.1
make image RELEASE=15.1 BUILD=1
```

## Build on Linux or macOS with a FreeBSD VM

The scripts need FreeBSD (`pkg` with pkgbase, `fetch`, `makefs`, `mkimg`, `kldxref`, `pw`) and an aarch64 host for the modules. On Linux or macOS, with docker (Linux) or qemu (macOS) installed, `scripts/vm/` runs the whole build in a FreeBSD arm64 VM:

```sh
make vm-image RELEASE=15.1 BUILD=1     # out/freebsd-rpi-15.1-1.img and .sha256
make vm-shell                          # root shell in the VM (VM_CMD="uname -a" runs one command)
make vm-clean                          # delete ./vm (VM disk and cache)
```

What happens (steps 1 to 5 seen on x86-64 Linux with docker, no KVM for aarch64 **[M]**; step 6 and a whole run **[U]**):

1. `scripts/vm/vm.sh` builds the container of `scripts/vm/Dockerfile` (Debian with qemu, UEFI firmware, `genisoimage`, `openssh-client`) and runs `scripts/vm/vmctl.sh` in it, with `./vm` mounted as `/vm`, the repository read-only as `/repo` and `./out` as `/out`.
2. `vmdisk.sh` downloads `FreeBSD-<VM_RELEASE>-arm64-aarch64-BASIC-CLOUDINIT-ufs.qcow2.xz` from `download.freebsd.org/releases/VM-IMAGES`, checks it against the `CHECKSUM.SHA256` published next to it (the checksum file itself arrives over TLS; it is not signed here), unpacks it to `vm/disk.qcow2` and grows it to `VM_DISK_GB`. Later runs reuse the disk, and with it the package, source and driver cache in `/root/cache`.
3. A throwaway ssh key (`vm/id_ed25519`) goes to root through a NoCloud seed (`vm/seed.iso`, label `cidata`, read by nuageinit at the first boot).
4. qemu boots the VM (machine `virt`, `-cpu max`, TCG, virtio disk and network, ssh forwarded to 127.0.0.1:`VM_SSH_PORT` inside the container; console in `vm/console.log`). The first boot upgrades the base system and takes several minutes; later boots are shorter.
5. The repository is copied into the VM (`/root/freebsd-rpi`, without `.git`, `vm`, `cache`, `work`, `out`) and `scripts/vm/guest.sh` runs `make fetch`, `make modules`, `make image` as root with `CACHE=/root/cache`, `WORK=/root/work`, `OUT=/root/out`.
6. `/root/out` is copied to `./out`, the guest is powered off, and the files in `./vm` and `./out` are given back to your user.

### Native on macOS with Apple silicon, and KVM on aarch64 Linux

`vm.sh` picks the way to run qemu from `uname -s` and `uname -m` (`scripts/vm/vmhost.sh`):

| Host | Mode | qemu accelerator | Speed |
| --- | --- | --- | --- |
| Linux x86-64 | docker | `-accel tcg -cpu max` (emulation) **[M]** | slow: the first boot alone took about 13 minutes; a whole build is not timed **[U]** |
| macOS arm64 (M1 and later) | native, no docker | `-accel hvf -cpu host` **[U]** | close to native speed, expected several times faster |
| Linux aarch64 with `/dev/kvm` | docker, `--device /dev/kvm` | `-accel kvm -cpu host` **[U]** | close to native speed |
| anything else | docker | TCG | slow |

On macOS docker runs a Linux VM without HVF, so qemu inside a container would fall back to emulation; the script therefore runs `vmctl.sh` directly on the Mac. Install the tools once and use the same targets:

```sh
brew install qemu xz     # qemu-system-aarch64, UEFI files in $(brew --prefix)/share/qemu, xz; the seed ISO is made with hdiutil
make vm-image RELEASE=15.1
```

The UEFI code and variable store are taken from `VM_FW_DIR` (default `$(brew --prefix)/share/qemu`: `edk2-aarch64-code.fd`, `edk2-arm-vars.fd`; on Debian and Ubuntu `/usr/share/AAVMF`). `VM_MODE=docker|native` overrides the choice. The macOS path is written from the qemu and Homebrew documentation and covered by host tests with a stubbed `uname`; it has not been run on a Mac **[U]**: the check is `make vm-image` on an Apple silicon Mac.

A `make vm-shell` that is already running a VM is reused by a second `vmctl.sh shell` in the same container (`docker exec`); a VM is never started twice on one port.

| Knob | Default | Meaning |
| --- | --- | --- |
| `RELEASE`, `BUILD` | 15.1, 1 | release and build number of the image |
| `USB_DEVICE`, `RELEASE_BUILD` | off, unset | passed to the build, see below |
| `VM_RELEASE` | `15.1-RELEASE` | FreeBSD VM image the build runs in (any directory of `VM-IMAGES` with a BASIC-CLOUDINIT image) |
| `VM_CPUS`, `VM_MEM` | 12, 8G | qemu CPUs and memory; under TCG more CPUs make the driver builds faster |
| `VM_DISK_GB` | 40 | virtual size of the VM disk, fixed when the disk is made (`make vm-clean` to change) |
| `VM_SSH_PORT` | 2222 | ssh port inside the container |
| `VM_BOOT_WAIT` | 1800 | seconds to wait for ssh before giving up |
| `VM_MODE`, `VM_FW_DIR` | by host, Homebrew `share/qemu` | docker or native; UEFI files for native mode |
| `VM_DIR`, `OUT` | `./vm`, `./out` | where the VM disk and the result live |
| `VM_BASE_URL` | download.freebsd.org VM-IMAGES | mirror of the VM images |

Time on the test machine (32 cores, TCG): first boot about 5 minutes, fetch about 3, modules about 25 (the six drivers compile under emulation), image under 5. A second run skips the downloads. Needs about 8 GB of memory and 10 GB of disk beyond the cache.

## Hosts

| Step | Host | Root |
| --- | --- | --- |
| `fetch.sh` | FreeBSD, any architecture, with `/usr/share/keys/pkgbase-<major>` | no |
| `build-modules.sh` | FreeBSD arm64 (a Pi 5 works), same major release | no |
| `build-image.sh` | FreeBSD, any architecture | yes |

Modules are compiled against the kernel sources of the target release (the `FreeBSD-src-sys` package), not against the host's `/usr/src`, so a 15.1 host can build modules for 15.2. Cross-building modules on amd64 is not tested; the script refuses a non-aarch64 host.

16.0 is not released yet: it is built from the snapshots of CURRENT (`snapshotReleases` in `release.sh`), whose packages are in `base_latest`, `latest` and `kmods_latest` and carry the signature of the ports key (`/usr/share/keys/pkg`), which a 15.x host has. Drivers that do not build against 16 are left out through `driverReposNot` in `components.conf` (today audio and rp1). Once 16.0 is released, take it out of `snapshotReleases`; the host then needs `/usr/share/keys/pkgbase-16`.

## Where each part comes from

All pins are in [scripts/components.conf](../scripts/components.conf).

| Part | Source | Checked by |
| --- | --- | --- |
| Base system: `FreeBSD-set-minimal`, `FreeBSD-kernel-generic`, `FreeBSD-ssh`, `FreeBSD-ntp`, `FreeBSD-bsdconfig` (for `sysrc`), `FreeBSD-bluetooth` and `FreeBSD-bluetooth-lib` (`hccontrol`, `l2ping`, `sdpd`, `hcsecd`, libbluetooth; 0.6 MiB installed) | pkgbase, `pkg+https://pkg.FreeBSD.org/FreeBSD:<major>:aarch64/base_release_<minor>` | pkg, signing keys `/usr/share/keys/pkgbase-<major>` |
| Kernel sources for the modules: `FreeBSD-src-sys` | same pkgbase repository | pkg |
| Raspberry Pi firmware (`start*.elf`, `fixup*.dat`, DTBs, overlays) | port `sysutils/rpi-firmware`, `FreeBSD:<major>:aarch64/quarterly` | pkg, keys `/usr/share/keys/pkg` |
| `u-boot.bin` (Pi 2 v1.2, Pi 3 B, Pi 4, Pi 400, Zero 2 W) | port `sysutils/u-boot-rpi-arm64`, same repository | pkg |
| `RPI_EFI.fd` and `bcm2712-rpi-5-b.dtb` (Pi 5) | `worproject/rpi5-uefi` release v0.3, `RPi5_UEFI_Release_v0.3.zip` | SHA-256 in `components.conf` |
| Driver modules | `drivers/{wifi,bluetooth,audio,soc,rp1,fan}` of `spagu/freebsd-rpi-drivers`, one source archive at the pinned ref | built from source; archive SHA-256 in `components.conf` |
| Wi-Fi firmware | `drivers/wifi/tools/fetch-firmware.sh`, one set per board | SHA-256 in `drivers/wifi/tools/firmware.list` |
| Bluetooth firmware | `drivers/bluetooth/tools/fetch-firmware.sh` | SHA-256 in `drivers/bluetooth/tools/firmware.list` |

`driversRepo`, `driversRef` and `driversSha256` in `components.conf` name the one drivers repository, its release tag and the SHA-256 of its source archive (`sha256sum` of `https://github.com/spagu/freebsd-rpi-drivers/archive/<tag>.tar.gz`); `build-modules.sh` checks the archive against it, and a mismatch stops the build. `driverDirs` has one line per driver: `driver make-targets`. The pinned ref is `v1.0.0`. A ref of `main` is not allowed in a release image: `RELEASE_BUILD=1 make modules RELEASE=15.1` stops on a sha256 of `-`. The ports pin the same tag; `scripts/check-ports.sh` compares them.

## Step 1: fetch

```sh
sh scripts/fetch.sh 15.1
```

1. Writes `cache/15.1/repos/FreeBSD.conf` with two repositories: `FreeBSD-base` (pkgbase of 15.1) and `FreeBSD-ports` (quarterly).
2. `pkg update` with `ABI=FreeBSD:15:aarch64` and `IGNORE_OSVERSION=yes`, its database in `cache/15.1/db`, so the host's own pkg database is never touched.
3. Downloads the base packages into `cache/15.1/pkg` (installed in step 3).
4. Downloads `rpi-firmware` and `u-boot-rpi-arm64` and unpacks them into `cache/15.1/boot/`.
5. Downloads the Pi 5 UEFI archive, checks its SHA-256 and unpacks it into `cache/15.1/uefi/files/`.

## Step 2: modules

```sh
sh scripts/build-modules.sh 15.1
```

1. Installs `FreeBSD-src-sys` of 15.1 into `cache/15.1/src`; `SYSDIR` points there. `pkg -r ROOT` looks for the signing keys and the catalogue under ROOT, so `pkgRootPrepare` (`scripts/lib/common.sh`) first copies `/usr/share/keys/pkgbase-<major>` into ROOT and runs `pkg update -r FreeBSD-base` there; the image root is prepared the same way.
2. Downloads the source archive of the drivers repository at `driversRef` once, then for each driver of `driverDirs` runs its make targets in `drivers/<driver>` (`module`, `modules` or `all`, listed in `components.conf`). The log of a failed build is `cache/15.1/drivers/<driver>.log`.
3. Copies every `.ko` into `cache/15.1/modules/`, except the diagnostic `rpibtmu` and `rpibtuart`.
4. Wi-Fi firmware for each board (Pi 4, Pi 400, Pi 5, Zero 2 W, Pi 3 B) into `cache/15.1/firmware/` under the names `cywfm` asks for; Bluetooth patch files into `cache/15.1/firmware-bt/`.
5. The Bluetooth programs (`btTools` in `components.conf`), the `rpibt` rc script and the manual pages of the modules and programs that are built, as a tree under `/usr/local`, into `cache/15.1/tools-bt/`.

## Step 3: image

```sh
sh scripts/build-image.sh 15.1 1
```

1. **Licence check**: every component in `licenceComponents` needs its texts in `licences/<name>/` (`LICENCE` or `LICENCE.<part>`) and a section in `licences/README.md`, and `licences/` holds no other directory, or the build stops. The same check alone: `make licences`.
2. **Root file system** (`work/15.1/root`): pkgbase install with `pkg -r`; `files/fstab`, `files/rc.conf`, `files/loader.conf`; `files/rc.d/rpi_modules` to `/etc/rc.d` (mode 0555) with its library `files/rpi_boards.sh` to `/usr/local/share/freebsd-rpi/boards.sh`; `files/rc.d/rpi_keys` with `files/rpi_keys.sh` (`keys.sh`, also in the armv7 image); modules to `/boot/modules` (then `kldxref`), Wi-Fi firmware to `/boot/firmware`, Bluetooth firmware to `/usr/local/share/rpibt/firmware`; the Bluetooth programs, `rpibt` and the manual pages to `/usr/local` (`sbin`, `etc/rc.d`, `share/man`); licences to `/usr/share/doc/freebsd-rpi/licences`; the package repository settings, `freebsd-rpi-update` and `freebsd-rpi-check` (next section).
3. **Accounts**: as in the stock RPI image, `root` with password `root` and `freebsd` (group wheel) with password `freebsd`. Change both at the first login (see [First login](#first-login)).
4. **FAT partition** (`work/15.1/efi`): firmware files and overlays as the stock image copies them, `u-boot.bin`, `RPI_EFI.fd` with the Pi 5 device tree of the same UEFI release, the FreeBSD loader as `EFI/BOOT/bootaa64.efi`, [files/config.txt](../files/config.txt), the key template `rpi-full/authorized_keys` (see [First login](#first-login)), and `licences/`.
5. **Staged files**: every file of the FAT partition, `/boot/modules`, `/boot/firmware` and `/usr/local/share/rpibt/firmware` must match a line of [licences/manifest](../licences/manifest); the build lists each file that does not and stops (`make licences STAGE=work/15.1` runs it alone).
6. **File systems**: the pkg catalogue and package cache are removed from the root (the database of installed packages stays, for base upgrades on the board); `makefs -t ffs` (label `rootfs`, `ROOT_FREE` free space, default 5%: growfs gives the root the whole card at first boot, so free space in the image only makes the download bigger) and `makefs -t msdos` (FAT16, 50 MB, label `EFI`).
7. **Image**: `mkimg` builds a BSD-labelled slice with the UFS partition, then an MBR with the FAT partition first and active, as the stock image. The root grows to the card at first boot: `growfs_enable`, and the empty file `/firstboot`, without which rc skips growfs (rc removes it after that boot).
8. Writes `out/freebsd-rpi-15.1-1.img`, the download copy `out/freebsd-rpi-15.1-1.img.xz` (`xz -9`, all cores; `COMPRESS=none` skips it) and a SHA-256 file for each. The first build on an Apple M2, with 25% free space, gave a 566 MB image **[M]** (owner); the size with 5% and the size of the `.xz` are not measured yet **[U]**.

## Package repository and driver updates

Driver-only updates reach an installed image through a signed pkg repository, so a new driver needs no new image.

**Ports.** The packages are built from FreeBSD ports kept in [spagu/freebsd-ports](https://github.com/spagu/freebsd-ports); that repository explains how to use them on their own. Here, `scripts/ports.conf` names the commit to build from (`portsCommit`, `portsSum`) and says which port belongs to which driver and architecture. The build stops when a port's `GH_TAGNAME` differs from the driver ref in `components.conf` (`scripts/check-ports.sh`). The image and `freebsd-rpi-update` use the aarch64 packages only; the amd64 ports are for one laptop.

**Packages.** `make packages RELEASE=15.1` (FreeBSD host, root) builds the ports of this machine's architecture (`PKG_ARCH`, default `uname -p`) against the ports tree at `portsBranch` (`PORTS_DIR` names an existing tree) and the kernel sources of the release. The packages land in `out/packages/15.1/`. `make vm-packages RELEASE=15.1` does the same in the build VM and signs the repository. The aarch64 packages are built this way; the amd64 ones have not been built yet.

**Bumping a driver.** Tag the driver, then run `sh scripts/update-port.sh -C <checkout of freebsd-ports> -p <category>/<port> vX.Y.Z` and commit and push there. In `scripts/ports.conf` set `portsCommit` to that commit and `portsSum` to what `scripts/assemble-ports.sh -s` prints; in `components.conf` set the driver's ref and SHA-256, which `update-port.sh` prints.

**Key.** `sh scripts/make-signing-key.sh` creates an RSA 4096 pair with OpenSSL (the type every `pkg` verifies with `signature_type: "pubkey"`; `pkg-repo(8)` also lists ecdsa and eddsa, which need a new enough `pkg` on every image). The private key goes to `~/.config/freebsd-rpi/pkg-signing.key` (mode 0600, outside the repository, never overwritten; `*.key` is in `.gitignore`), the public key to `files/keys/freebsd-rpi.pub`, which is committed and staged into the image as `/usr/local/etc/pkg/keys/freebsd-rpi.pub`: `/usr/local/etc/pkg` is where `pkg.conf(5)` reads local additions and base upgrades leave it alone, unlike `/usr/share/keys/pkg`, which belongs to the base system. The key stays on the maintainer's machine (the VM step gets a copy for the signing step only and removes it); the secret `PKG_SIGNING_KEY` of `spagu/freebsd-raspberry` is no longer used. Losing or replacing the key means a new image: installed images trust only the key they shipped with.

**Image side.** `build-image.sh` writes `/usr/local/etc/pkg/repos/freebsd-rpi.conf` (`signature_type: "pubkey"`, enabled) and the key, and installs `freebsd-rpi-update` to `/usr/local/sbin` with `freebsd-rpi-update(8)`. Without `files/keys/freebsd-rpi.pub` the repository is left out with a warning (the tool is still installed); `RELEASE_BUILD=1` makes it an error.

**Repository URL.** One variable: `pkgRepoUrl` in `scripts/components.conf`, default `https://freebsd.tradik.com/m/ports/${ABI}/@KMODS@`, overridden per build with `PKG_REPO_URL` (`make image PKG_REPO_URL=...`; `@KMODS@` becomes `kmods_<minor>`, `${ABI}` is expanded by `pkg`). Any scheme `pkg` supports works, for example `file:///mnt/usb/${ABI}/kmods_1` for a directory or USB stick, or `ssh://`; `freebsd-rpi-update` only names the repository, never the URL.

**Host requirements.** The tree is plain static files; a host needs: serve files unchanged over HTTP (HTTPS for anything public), with `:` allowed in path names (`FreeBSD:15:aarch64`), no listing, rewriting or compression of `.pkg` files, and the layout below. The signature, not the transport, protects the packages.

```
<base URL>/FreeBSD:15:aarch64/kmods_1/meta.conf
                                      packagesite.pkg
                                      data.pkg
                                      All/freebsd-rpi-*-kmod-<version>.pkg
<base URL>/index.html
```

**Publishing.** `SIGNING_KEY=<private key> make repo RELEASE=15.1` (`scripts/publish-repo.sh`, on the machine that built the packages) runs `pkg repo` over them, signed, and writes the tree of its ABI to `out/site/` and `out/pkg-repo-<arch>.tar.gz` (the ABI tree and `ports/`). `make vm-packages RELEASE=15.1` does packages and repo for the Pi in the VM (aarch64 under HVF on the Apple M2; the key is read from `~/.config/freebsd-rpi/pkg-signing.key` or `PKG_SIGNING_KEY_FILE`, copied into the VM for the signing step only and removed after, also after a failure) and copies `out/pkg-repo-aarch64.tar.gz` back. The laptop does `make packages repo` natively; copy its `out/pkg-repo-amd64.tar.gz` next to the other. `make publish TAG=pkg-<date>` (`scripts/publish-release.sh`, by hand; `-n` only builds the archive) merges the archives, writes `ports/` and `freebsd-rpi-ports.tar.gz` with `freebsd-rpi-ports.tar.gz.sha256` and `index.html` (meta tags, GTM placeholder gated by consent as the site requires, no link to `ports/` (no directory listing), which port is for which machine, `pkg` repository config and how to build from the overlay), packs `out/pkg-repo.tar.gz`, attaches it to the release `TAG` of `spagu/freebsd-raspberry` (`gh release create` or `upload --clobber`) and runs `gh workflow run deploy.yml`, whose deploy unpacks the newest `pkg-*` release at `m/ports/`. The workflow `packages.yml` of that repository is gone. Each archive holds the current version of every package; older versions are not kept.

**Checking a board.** `freebsd-rpi-check` prints one line per function, with the row names of the board table at https://freebsd.tradik.com/rpi/: `ok` (it answered), `look` (the driver is there, try it by hand), `none`, `FAIL`. The last row, `Boot loader`, compares the loader on the FAT partition with `/boot/loader.efi`: `look` when they differ (next paragraphs). It only reads. On any other FreeBSD card run it over ssh: `ssh root@board sh -s < files/freebsd-rpi-check`. It does not replace the tests of the driver repositories, which load modules and switch pins.

**Updating an image.** `freebsd-rpi-update -l` lists installed and available versions, `-n` is a dry run, plain `freebsd-rpi-update` runs `pkg upgrade -g -r freebsd-rpi 'freebsd-rpi-*-kmod'` (only the driver packages), `kldxref /boot/modules`, and names loaded modules whose file changed (reload them or reboot). Exit codes: 0 done, 1 error, 2 usage, 3 updated and a reload or reboot is needed.

**After a base upgrade: the loader.** The firmware (U-Boot or the Pi 5 UEFI) starts the loader from the FAT partition: `EFI/BOOT/bootaa64.efi`, on armv7 `EFI/BOOT/bootarm.efi`. A new image gets it from `/boot/loader.efi` of the same release (`stageBoot`), but a base upgrade on the board (`pkg upgrade` with pkgbase, `freebsd-update` on a stock card) replaces only `/boot/loader.efi` and `/boot/lua`. An old loader with new Lua files prints `BOOT LOADER IS TOO OLD. PLEASE UPGRADE.` at every boot (`stand/lua/core.lua` asks for loader 3.0) and still boots. So after each base upgrade run `freebsd-rpi-check` and, when the `Boot loader` row says `look`, `freebsd-rpi-update -b` as root (`-n -b` only says what it would do), then reboot. `-b` upgrades no package and is never run by another tool. Its steps:

1. `/boot/loader.efi` must exist; the name on the FAT partition follows `uname -p`.
2. The FAT partition is the first mount point of `/boot/efi` (our images) and `/boot/msdos` (stock images), read from `df`. Without one, or without a loader in `EFI/BOOT` there, it stops: it does not create a loader on a card that starts another way.
3. When the two files are the same it says so and writes nothing.
4. Free space: the size of both files and 128 KiB must fit, or it stops.
5. The old loader is copied to `bootaa64.old` (`bootarm.old`) and compared.
6. The new one is copied to `bootaa64.new`, written out with `sync` and compared with `/boot/loader.efi`. When they differ the copy is removed and the old loader stays.
7. The new file is renamed over the loader and compared again; when that fails the backup is copied back.

Exit code 0 when the loader was replaced or is current, 1 in every other case, with the reason. Recovery when the board no longer starts: in another computer copy `EFI/BOOT/bootaa64.old` over `EFI/BOOT/bootaa64.efi`. The lite and micro images have no base upgrade: a new image brings its loader. Tested on the host with stubs (`tests/sh/test_update.sh`); not run on a board **[U]**, and the compare may be answered from the buffer cache, not from the card.

## config.txt

One file for every board; the firmware applies a section only on the boards it names.

| Section | Boards | Boot path |
| --- | --- | --- |
| `[pi3]`, `[pi02]`, `[pi4]` | Pi 3 B, Zero 2 W, Pi 4, Pi 400 | `kernel=u-boot.bin`, device tree at `0x4000` |
| `[pi2]` | Pi 2 Model B v1.2 (experimental) | the same, without the Bluetooth overlay (the board has none) |
| `[pi5]` | Pi 5 | `armstub=RPI_EFI.fd`, ACPI |

`dtoverlay=mmc` stays under `[pi4]` only: on a Zero 2 W it switches the Wi-Fi bus off. Whether `[pi3]` also matches the Zero 2 W does not matter, because both sections carry the same lines.

`core_freq=250` and `core_freq_min=250` in `[pi3]` and `[pi02]` are for the SD card: the SD host makes its clock from the core clock. On a Zero 2 W with the default 400 MHz, a 32 GB SDHC card from 2015 gave CRC errors while the card was identified and the kernel panicked at boot (`bcm_sdhost_command: still HC_CMD_ENABLE on exit`, 5 times) or stopped at `mountroot>` (once); with 250 MHz the same card booted 3 of 3 times and held 500 MB of writes **[M]** (2026-12-12). The mini UART route of Bluetooth needs the same two lines. On the Pi 3 B the setting is not tried for this purpose **[U]**.

The firmware applies `[pi2]` to both versions of the Pi 2. Only the v1.2 (BCM2837) can go on from there: `arm_64bit=1` asks for a 64-bit start, which the 32-bit v1.1 cannot do: a v1.1 with this card stops at the rainbow screen and prints nothing on the serial port **[M]**. FreeBSD's own `FreeBSD-15.2-RELEASE-arm-armv7-GENERICSD.img` starts on it, with sound, Ethernet, CPU frequency and watchdog in the kernel **[M]**. The v1.2 path is **[U]**: that the firmware loads `bcm2710-rpi-2-b.dtb` for it, that `u-boot-rpi-arm64` runs on it, and which model string the kernel sees, are not taken from a boot. The device tree file on the card says `Raspberry Pi 2 Model B rev 1.2` **[M]** (read from the image); the firmware usually rewrites the model with `Rev`, so `rpi_modules` matches both spellings.

## USB device mode (Zero 2 W)

```sh
make image RELEASE=15.1 USB_DEVICE=serial    # or net, serialnet; default off
```

`scripts/lib/usbdevice.sh` runs after both trees are staged and, for a mode other than `off`:

1. copies `overlays/dwc2.dtbo` from the firmware package to the FAT partition and appends `dtoverlay=dwc2,dr_mode=peripheral` in a `[pi02]` section of `config.txt`, closed by `[all]`;
2. appends to `/boot/loader.conf`: `usb_template_load="YES"`, `hw.usb.template` (`serial` 3, `net` 1, `serialnet` 8), `umodem_load` and/or `if_cdce_load`;
3. for serial: adds `ttyU0 "/usr/libexec/getty 3wire" vt100 on` to `/etc/ttys`; for net: `ifconfig_ue0="inet 192.168.7.2 netmask 255.255.255.0"` in `/etc/rc.conf` (give the host 192.168.7.1/24).

On a running card the same is done by hand: add the overlay line to `config.txt`, the lines above to `loader.conf`, reboot. Check with `dmesg | grep -i dwcotg`, `usbconfig`, `sysctl hw.usb.template`. Untested on a board **[U]**; `ue0` and `ttyU0` are the expected names. With the `dwc2` overlay present in the firmware package **[U]**: the build stops if it is missing.

## Lite image

`make image-lite RELEASE=15.1` (FreeBSD, root, after `fetch` and `modules`) or `make vm-image-lite RELEASE=15.1` (the whole pipeline in the VM, on the Apple M2 as `vm-image`) writes `out/freebsd-rpi-lite-15.1-1.img`, the download copy `.img.xz` and a SHA-256 file for each. The full image above is unchanged. The first build (15.1, Apple M2 VM, 2026-12-12) gave a 71 MiB `.img` and a 26 MiB `.img.xz` **[M]**; without the unused firmware variants (`liteFirmwareSkip`) the second build gave 51 MiB and 24 MiB **[M]**, still above the goal of 10 to 20 MB as `.img.xz`. Where the size is **[M]**: `boot/mfsroot.gz` 16.3 MiB (the root is 37 MB unpacked: `/rescue/rescue` 17 MB, `libcrypto` 5 MB, `libc` 2 MB, Wi-Fi firmware 2.9 MB, our modules 0.9 MB), the kernel 14.5 MiB (4.4 MiB under xz), `start.elf` and `start4.elf` 5.1 MiB. xz gains nothing on `mfsroot.gz`, so the root is most of the download. Fast boot is **[U]**: the image has not been booted on a board and no boot time has been measured. The build prints the parts (the list of sizes after "sizes", the largest kernel modules); copy those numbers here when the image is made smaller.

### Layout

One MBR, one FAT16 partition (label `EFI`, active), no UFS partition. It holds what the full image's FAT partition holds, less the firmware variants `config.txt` does not ask for (`liteFirmwareSkip`: the `_x`, `_db` and `_cd` files of `start*.elf` and `fixup*.dat`, 16.5 MiB; `liteFirmwareTrim` stops the build when `config.txt` selects one) (firmware, `u-boot.bin`, `RPI_EFI.fd`, loader as `EFI/BOOT/bootaa64.efi`, `config.txt`, `licences/`, staged by the same `stageBoot`) and, for the loader, `boot/kernel/kernel` (GENERIC from `FreeBSD-kernel-generic`), `boot/lua`, `boot/defaults`, `boot/loader.conf` ([files/lite/loader.conf](../files/lite/loader.conf)) and `boot/mfsroot.gz`. The loader reads the kernel and the root from FAT, loads the gzip-compressed UFS image into memory and the kernel mounts it as root (`vfs.root.mountfrom="ufs:/dev/md0"`). Every board boots as the full image does (config.txt sections, u-boot or UEFI).

Why a memory root and not a read-only UFS on the card: one partition, nothing to grow or fsck, the root is writable (`/etc` for dhclient and the like) and a power loss cannot damage it; the card is only read at boot. The price is RAM (the unpacked root, about its size in the report **[U]**, from the 512 MB of a Zero 2 W) and the time the loader needs to unpack `mfsroot.gz` **[U]**, which is why the root is gzip and not xz (the loader only reads gzip). Compare with an uncompressed `mfsroot` or a UFS partition once both times are measured **[U]**.

The memory root (`work/lite-15.1/root`, `scripts/lib/litestage.sh`):

- `/rescue/rescue` from `FreeBSD-rescue`, one crunched binary (sh, init, ifconfig, dhclient, mount, kldload, ...), stripped; every command name is a symlink to it in `/rescue`, `/bin` and `/sbin`; `/sbin/init` is the rescue init. A file of `/rescue` that is not a hard link to the binary (`dhclient-script`) is copied as it is.
- Programs `/rescue` lacks (`liteExtraBins`: sshd with its helpers sshd-session and sshd-auth, ssh-keygen, wpa_supplicant, ntpd, getty) stripped, with exactly the libraries `ldd` lists for them, plus `ld-elf.so.1`, `dhclient-script` and the account files (`liteExtraFiles`).
- Kernel modules GENERIC lacks (`liteKernelModules`: wlan, crypto, netgraph and the Bluetooth ones) in `/boot/kernel`, our modules in `/boot/modules` (stripped, `kldxref`), Wi-Fi firmware in `/boot/firmware` and `boards.sh`. Bluetooth firmware and `freebsd-rpi-update` are left out.
- [files/lite/rc](../files/lite/rc) replaces `/etc/rc` and rc.d: tmpfs on `/var` and `/tmp`, FAT mounted read-only on `/boot/efi`, the board's modules (`modulesRun`, as `rpi_modules`), Wi-Fi, DHCP on every interface, sshd, ntpd. The memory root is made writable first (`mount -u -o rw /`; the kernel mounts it read-only). The console runs a root shell without a password: `getty` with the entry `console` of [files/lite/gettytab](../files/lite/gettytab), which runs [files/lite/console-login](../files/lite/console-login) in place of `login` (a shell named directly in `ttys` gets the terminal name as a script to run and exits). [files/lite/dhclient-enter-hooks](../files/lite/dhclient-enter-hooks) sets `resolvconf_enable=NO`, so `dhclient-script` writes `/etc/resolv.conf` itself (there is no `/sbin/resolvconf`). The small termcap of the base system (`/etc/termcap.small`: vt100, xterm) is `/usr/share/misc/termcap`.

### Settings from the FAT partition

Edit the card on any computer; files in `rpi-lite/` (templates from [files/lite/lite.conf](../files/lite/lite.conf)), read at every boot:

| File | Meaning |
| --- | --- |
| `lite.conf` | sh assignments: `hostName`, `wlanDevice`, `modulesAdd`, `modulesSkip`, `sshEnable`, `ntpEnable` |
| `authorized_keys` | ssh public keys for root (sshd takes keys only, no passwords) |
| `wpa_supplicant.conf` | Wi-Fi network, for what `ssid` and `password` in `/wifi.conf` cannot say (see "Wi-Fi at the first boot") |
| `ssh_host_ed25519_key`, `.pub` | optional: keeps the host key; without them a new key is made at each boot |

### Updates, limits

There is no pkg and no package database on the board. To update, write the new image, or replace on the FAT partition `boot/kernel/kernel`, `boot/mfsroot.gz` (a new root; `boot/mfsroot` in the micro image) and the firmware files. Changes made on the running board (files in `/etc`, installed programs) are gone at the next boot. No man pages, no compiler, no `freebsd-rpi-update`, no Bluetooth firmware, no `growfs`. The licences are on the FAT partition (`licences/`), as in the full image; `checkStaged` checks the FAT files (now including `boot/` and `rpi-lite/`, see `licences/manifest`), `/boot/modules` and `/boot/firmware`.

### Checked in qemu, unverified on the boards

Both images boot in `qemu-system-aarch64 -machine virt` with the edk2 firmware and 512 MB of memory (2026-12-12, builds lite 8 and micro 7) **[M]**: the loader loads the kernel and the root (`/boot/mfsroot.gz` unpacked, or `/boot/mfsroot` as it is; the name in `loader.conf` is `/boot/mfsroot`, because the loader does not unpack a file it is asked for by a name ending in `.gz`), GENERIC mounts `/dev/md0`, rc mounts the FAT partition and reads `rpi-lite/`, DHCP sets the address and `/etc/resolv.conf`, sshd accepts a key from `rpi-lite/authorized_keys`, the console has its shell; about 355 MB (lite) and 374 MB (micro) of the 512 MB stay free. Not covered by qemu, **[U]** until a boot on each board: the Raspberry Pi firmware, u-boot and the Pi 5 UEFI path, the board detection and our modules, Wi-Fi with `wpa_supplicant`, the boot time.


- The module list `liteKernelModules` and which of them GENERIC has built in (a missing file is reported as a note). A module our drivers need and the list lacks shows as "rpi_modules: not loaded: ..." on the console; add it. `ls -S` of the scratch root's modules is in the build output.
- Boot time from firmware to the shell and to ssh, per board, against the full image.

### Micro image

`make image-micro RELEASE=15.1` or `make vm-image-micro RELEASE=15.1` (`scripts/build-lite.sh RELEASE N micro`) writes `out/freebsd-rpi-micro-15.1-1.img` and `.img.xz`: the lite image made as small to download as it gets with the GENERIC kernel. Measured (build 7): 65 MiB `.img`, 13.7 MiB `.img.xz` **[M]** (lite: 51 MiB and 24 MiB). Same layout, settings (`rpi-lite/`), rc and drivers as the lite image; the differences:

- No `/rescue` (17 MB) and no `FreeBSD-rescue`: the programs of `microBins` (init, sh, mount, ifconfig, dhclient, route, kldload, ls, ps, ping, sed, grep and the like, with sshd, ssh-keygen, wpa_supplicant and getty) from the base packages, dynamic, with the libraries `ldd` lists. The root is 28 MB against 43 MB. What a console session misses is added to `microBins` (paths checked against the 15.1 packages).
- No ntpd (`ntpEnable` is ignored): the clock starts at the build time of the kernel on boards without a battery clock.
- The root is `boot/mfsroot`, not compressed: xz packs it better than gzip, so the download is smaller; the `.img` is larger for it and the loader reads 28 MB from the card instead of unpacking 16 MB.
- GENERIC stays (14.5 MiB on the card, 4.4 MiB of the download); a kernel of our own is the next step down (BACKLOG.md).

## armv7 image

`make vm-image ARCH=armv7 RELEASE=15.1` (or `make fetch image ARCH=armv7` on a FreeBSD host) builds `out/freebsd-rpi-armv7-15.1-<n>.img` for the Pi 2 Model B v1.1. The cache is `cache/armv7-15.1`. Differences from the arm64 image:

- Base packages come from `FreeBSD:15:armv7/base_release_1`. They are signed with the key of the ports repository (`/usr/share/keys/pkg`), not the pkgbase key. There is no `base_release_2` for armv7, so 15.2 is refused.
- Boot packages (`rpi-firmware`, `u-boot-rpi2`) come from the `latest` repository; armv7 has no quarterly one.
- The FAT partition follows `release/arm/GENERICSD.conf`: firmware, `bcm2709-rpi-2-b.dtb`, `u-boot.bin`, the loader as `EFI/BOOT/bootarm.efi`, and [files/config-armv7.txt](../files/config-armv7.txt) as `config.txt`.
- No driver modules, no `rpi_modules`, `rpi_wifi`, package repository or `freebsd-rpi-update`: the drivers build for arm64 only. No lite or micro variant.

Not booted yet. qemu's `raspi2b` machine printed nothing with this u-boot, so the first check has to be a board.

## One build at a time in the VM

`vm-image`, `vm-image-lite`, `vm-image-micro` and `vm-packages` take the lock `vm/build.lock` and stop when another build holds it: a second build would replace the repository copy in the VM under the first ("make: getcwd: No such file or directory") and power the VM off when it ends. After a killed build remove the directory by hand.

## Publishing the images

`make release-images TAG=v<release>-<build>` (`scripts/release-images.sh`, by hand, any host with `gh` logged in; `-n` only checks and lists) attaches every `out/freebsd-rpi-*.img.xz` (full, lite and micro) and its `.sha256` file to the GitHub release `TAG` of `spagu/freebsd-rpi-images` (`IMAGE_REPO`). Each image is checked against its `.sha256` file first; a mismatch stops before anything is uploaded. A new release is a pre-release unless `PRERELEASE=0`; an existing one gets the files replaced (`--clobber`). The notes list each file with its SHA-256, after the text of `RELEASE_NOTES`. The raw `.img` files are not attached, and the images are not kept in git (`out/` is ignored). A release that is not a pre-release also needs what BACKLOG.md lists for it: `RELEASE_BUILD=1`, a boot on every board and the GPL sources next to the image.

## Wi-Fi at the first boot

A board without Ethernet (Zero 2 W) has to join a network before anyone can reach it. Every image (full, lite, micro) has the file `wifi.conf` at the top of the FAT partition; after writing the card, open it on any computer, remove the `#` and fill in:

```
ssid=MyNetwork
password=MyPassword
country=PL
```

The text after `=` is taken as it is (spaces and any character allowed, no quotes needed; a file saved on Windows is fine). An empty `password` is an open network; a password of fewer than 8 or more than 63 characters is refused with a message on the console. The file is read at every boot. The password stays on the card in plain text.

- Full image: `/etc/rc.d/rpi_wifi` (after `rpi_modules`, before `netif`) writes `/etc/wpa_supplicant.conf` and adds to `/etc/rc.conf.d/network` the lines `wlans_cywfm0="wlan0"`, `ifconfig_wlan0="WPA DHCP"` and, with a `country` that `/etc/regdomain.xml` knows, `create_args_wlan0="country PL"` (a line of that name already there stays). The last one sets the country of the kernel, which `wpa_supplicant.conf` alone leaves at FCC/US. Without an `ssid` in `wifi.conf` it touches nothing, so Wi-Fi set up by hand stays. Knobs: `rpi_wifi_enable`, `rpi_wifi_device`, `rpi_wifi_file`.
- Lite and micro images: rc makes `/var/run/wpa_supplicant.conf` from it, unless `rpi-lite/wpa_supplicant.conf` is there (for what `ssid` and `password` cannot say). `wlan0` is made with the `country` of `wifi.conf` in both cases.

The parsing and the rc script are tested on the host (`tests/sh/test_wifi.sh`), and in qemu (2026-12-12) **[M]**: the full image (build 3) wrote both files and netif tried to make `wlan0` on `cywfm0`; lite 9 and micro 8 made the wpa_supplicant settings from a file with Windows line ends and a password with spaces, quotes and `$`. On a Zero 2 W **[M]** the full image (build 9, 2026-12-14) joined a WPA2 network from `wifi.conf` at its first boot and grew the root to the card by itself; `create_args_wlan0="country GB"` gave `regdomain ETSI country GB` (build 4). Lite and micro are not tested on a board **[U]**. The same boot of the full image ran `pkg bootstrap`, `pkg update -r freebsd-rpi` and `pkg install freebsd-rpi-soc-kmod` against https://freebsd.tradik.com/m/ports/ with the public key of the image **[M]**.

## First login

- **Full image (and armv7):** `root` and `freebsd` have the passwords above (`stageRoot` in `scripts/lib/stage.sh`: `pw usermod -h 0` with `root` and `freebsd`). Console: either account. ssh: `sshd_enable="YES"` and the default `PermitRootLogin no`, so root is refused whatever the password; `ssh freebsd@<address>` with the password works **[U: password logins of sshd not tried on a board]**, then `su -`. The image has no key of its own.
- **ssh keys for the full image:** the FAT partition has `rpi-full/authorized_keys`, a template with comments only. Paste public keys into it, one per line, before the first boot. `/etc/rc.d/rpi_keys` (`KEYWORD: firstboot`, after `FILESYSTEMS`, before `sshd`) runs once, while `/firstboot` exists, and adds them to `~freebsd/.ssh/authorized_keys` (directory `0700`, file `0600`, owned by `freebsd`). Then `ssh freebsd@<address>` takes the key; the password still works too. Rules (`files/rpi_keys.sh`):
  - only lines of the form `type key [comment]` with a type sshd takes (`ssh-ed25519`, `ssh-rsa`, `ecdsa-sha2-nistp256/384/521`, `sk-ssh-ed25519@openssh.com`, `sk-ecdsa-sha2-nistp256@openssh.com`) are taken; key options (`command=`, `from=`, `restrict` ...), certificates and anything else are skipped and named in the boot log. Windows line ends and a byte order mark are fine.
  - the whole file is refused when it is over 64 KiB, is not a plain file, or holds a private key (`PRIVATE KEY`, PuTTY `.ppk`).
  - keys already in `authorized_keys` stay; only new ones are added. A symbolic link at `~freebsd/.ssh` or at the file is refused, never followed.
  - sshd settings are not changed: root stays refused over ssh and password logins stay as they were.
  - the file on the card is left as it is: it holds only public keys, and changes made to it after the first boot have no effect. A missing file or the template changes nothing.
  - knobs: `rpi_keys_enable` (on in the image), `rpi_keys_user` (default `freebsd`), `rpi_keys_file`.

  Not tested on a board **[U]**. The checks and the rc script are tested on the host (`tests/sh/test_keys.sh`).
- **Lite and micro images:** the console runs a root shell without a password. sshd has `PermitRootLogin prohibit-password` and no password login: root gets in with a key listed in `rpi-lite/authorized_keys` on the FAT partition (table under [Lite image](#lite-image)); without that file ssh refuses everyone. Wi-Fi comes from `wifi.conf`.

## Writing the card

```sh
sha256 -c "$(cut -d ' ' -f 1 out/freebsd-rpi-15.1-1.img.sha256)" out/freebsd-rpi-15.1-1.img
dd if=out/freebsd-rpi-15.1-1.img of=/dev/da0 bs=1m conv=sync status=progress
```

`/dev/da0` is an example: check the device name of the card reader first, since `dd` overwrites the device it is given.

## Tests

```sh
make test    # host tests, any POSIX sh: lite image (`test_lite.sh`), release table, helpers, staging, scripts, config.txt, ports list, assembler, checker and `update-port.sh`, `build-packages.sh` with stub `git`, `make` and `pkg`, signing key, repository settings with a non-default URL, publishing (`publish-repo.sh`, `publish-release.sh` and `release-images.sh` with a stub `gh`), `freebsd-rpi-update` (stub `pkg`, `kldstat`, `kldxref`; the loader refresh `-b` with stub `df`, `cp`, `mv`: FAT not mounted, full, loader current, replaced, copy that differs), board detection and module sets (`test_rpi_modules.sh`, stub `sysctl`, `kenv`, `kldload`)
make lint    # shellcheck
```

The tests run the scripts against stub `pkg`, `fetch`, `makefs` and friends: no network, no root, no FreeBSD host. There is no coverage tool for `sh` here: the tests are written so that every branch of the new scripts is run (stubs set the failure paths), checked by reading, not measured. They do not prove that an image boots or that the ports build and `pkg repo` accept the packages on 15.1; that is the board test in the backlog.
