# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# VM disk of the FreeBSD build VM: download and verify the official VM image,
# resize it, make the ssh key and the NoCloud seed.  Sourced by vmctl.sh,
# never run.  Uses vmDir, vmRelease and vmDiskGb; needs common.sh.

# Sourced: its variables are set or used by the caller.
# shellcheck disable=SC2034,SC2154

vmBaseUrl=${VM_BASE_URL:-https://download.freebsd.org/releases/VM-IMAGES}

# vmImageName: file name of the cloud-init (nuageinit) UFS qcow2 image.
vmImageName() { echo "FreeBSD-$vmRelease-arm64-aarch64-BASIC-CLOUDINIT-ufs.qcow2"; }

# vmDownload: fetch the compressed image and CHECKSUM.SHA256 into vmDir and
# stop unless the image matches the published SHA-256.  Kept for later runs.
vmDownload() {
	name=$(vmImageName)
	url=$vmBaseUrl/$vmRelease/aarch64/Latest
	[ -f "$vmDir/CHECKSUM.SHA256" ] || curl -fsSL -o "$vmDir/CHECKSUM.SHA256" "$url/CHECKSUM.SHA256" ||
	    die "download failed: $url/CHECKSUM.SHA256"
	want=$(sed -n "s/^SHA256 ($name.xz) = //p" "$vmDir/CHECKSUM.SHA256")
	[ -n "$want" ] || die "$name.xz is not in $vmDir/CHECKSUM.SHA256"
	if [ ! -f "$vmDir/$name.xz" ] || [ "$(sha256Of "$vmDir/$name.xz")" != "$want" ]; then
		say "downloading $name.xz"
		curl -fSL -o "$vmDir/$name.xz" "$url/$name.xz" || die "download failed: $url/$name.xz"
	fi
	[ "$(sha256Of "$vmDir/$name.xz")" = "$want" ] || die "checksum mismatch: $vmDir/$name.xz"
}

# vmDisk: vmDir/disk.qcow2, made once from the verified image and grown to
# vmDiskGb; an existing disk is reused (the cache inside it survives).
vmDisk() {
	[ ! -f "$vmDir/disk.qcow2" ] || return 0
	vmDownload
	say "preparing disk.qcow2 (${vmDiskGb}G)"
	xz -dc "$vmDir/$(vmImageName).xz" > "$vmDir/disk.qcow2.part"
	qemu-img resize -q "$vmDir/disk.qcow2.part" "${vmDiskGb}G"
	mv "$vmDir/disk.qcow2.part" "$vmDir/disk.qcow2"
	rm -f "$vmDir/seed.iso" "$vmDir/vars.fd"
}

# vmKey: ssh key pair of the build, made once.
vmKey() {
	[ -f "$vmDir/id_ed25519" ] || ssh-keygen -q -t ed25519 -N '' -C freebsd-rpi-vm -f "$vmDir/id_ed25519"
}

# vmSeed: NoCloud seed (volume label cidata) that gives root the build key.
vmSeed() {
	[ ! -f "$vmDir/seed.iso" ] || return 0
	seedDir=$vmDir/seed
	mkdir -p "$seedDir"
	printf 'instance-id: freebsd-rpi-vm\nlocal-hostname: rpibuild\n' > "$seedDir/meta-data"
	cat > "$seedDir/user-data" <<SEED
#cloud-config
users:
  - name: root
    ssh_authorized_keys:
      - $(cat "$vmDir/id_ed25519.pub")
runcmd:
  - sed -i '' -e 's/^#*PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
  - service sshd restart
SEED
	vmMakeIso "$seedDir" "$vmDir/seed.iso"
}

# vmMakeIso DIR ISO: ISO image of DIR, volume label cidata (genisoimage on
# Linux, mkisofs if installed, else hdiutil, which every macOS has).
vmMakeIso() {
	for isoTool in genisoimage mkisofs; do
		if command -v "$isoTool" > /dev/null 2>&1; then
			"$isoTool" -quiet -output "$2" -volid cidata -joliet -rock "$1"
			return 0
		fi
	done
	if command -v hdiutil > /dev/null 2>&1; then
		hdiutil makehybrid -quiet -iso -joliet -default-volume-name cidata -o "$2" "$1"
		return 0
	fi
	die "missing command: genisoimage, mkisofs or hdiutil"
}
