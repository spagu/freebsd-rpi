#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The freebsd-rpi authors
#
# files/rpi_keys.sh (authorized_keys from the FAT partition, checked and
# installed) and the rc script files/rc.d/rpi_keys with a fake rc.subr.

# Stubs are single-quoted sh bodies; "a && check ok || check fail" is the check idiom.
# shellcheck disable=SC2015,SC2016
NAME=keys
. "$(dirname "$0")/lib.sh"
mktmp
. "$REPO/files/rpi_keys.sh"
src=$WORK/authorized_keys
list=$WORK/list
home=$WORK/home/freebsd
myUid=$(id -u)
myGid=$(id -g)
modeOf() { stat -c %a "$1" 2> /dev/null || stat -f %Lp "$1"; }
ed='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAtL++WcleDb2F49RzZwsrITqV43qNBgFOotiM7E87U3'
rsa='ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQC7mZ0a/b+c='
ecd='ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBA=='
sk='sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIA=='

# keysFilter: public keys pass, with their comment; the rest is skipped.
printf '# comment\n\n%s me@laptop\r\n  %s\n%s  two  words \n%s\n%s' "$ed" "$rsa" "$ecd" "$sk" "$ed" > "$src"
out=$(keysFilter "$src" 2> "$WORK/err") && st=0 || st=$?
expectEq "keys pass, CR and repeats dropped" "0 $ed me@laptop
$rsa
$ecd two words
$sk" "$st $out"
expectEq "nothing to say about good keys" "" "$(cat "$WORK/err")"
e384='ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAI'
e521='ecdsa-sha2-nistp521 AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAI'
skE='sk-ecdsa-sha2-nistp256@openssh.com AAAAInNrLWVjZHNhLXNoYTItbmlzdHAyNTZAb3BlbnNzaC5jb20AAAAI'
printf '   \t\n   # indented comment\n%s\n%s\n%s\n' "$e384" "$e521" "$skE" > "$src"
out=$(keysFilter "$src" 2> "$WORK/err")
expectEq "the other key types pass, blank and indented comment lines left out" "$e384
$e521
$skE" "$out"
expectEq "blank lines are not named" "" "$(cat "$WORK/err")"
printf '\357\273\277%s\r\n' "$ed" > "$src"
expectEq "byte order mark of a Windows editor dropped" "$ed" "$(keysFilter "$src")"
for bad in \
    'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5' \
    "command=\"/bin/sh\" $ed" \
    "from=\"10.0.0.1\" $ed" \
    "restrict $ed" \
    'ssh-ed25519' \
    'ssh-ed25519 AAAAB3NzaC1yc2EAAAADAQABAAABAQC7' \
    'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA$(reboot)' \
    'ssh-ed25519-cert-v01@openssh.com AAAAIHNzaC1lZDI1NTE5LWNlcnQtdjAxQG9wZW5zc2guY29tAAAA' \
    'ssh-dss AAAAB3NzaC1kc3MAAACBAP' \
    '---- BEGIN SSH2 PUBLIC KEY ----' \
    'just some text'; do
	printf '%s\n%s\n' "$bad" "$ed" > "$src"
	out=$(keysFilter "$src" 2> "$WORK/err")
	expectEq "skipped: $bad" "$ed" "$out"
	expectIn "line named: $bad" "$WORK/err" "$src: line 1: not a public key, skipped"
done
long=$(printf '%09000d' 0 | tr 0 A)
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5%s\n' "$long" > "$src"
expectEq "a line over 8192 characters is skipped" "" "$(keysFilter "$src" 2> /dev/null)"
for priv in '-----BEGIN OPENSSH PRIVATE KEY-----' '-----BEGIN RSA PRIVATE KEY-----' 'PuTTY-User-Key-File-3: ssh-ed25519'; do
	printf '%s\n%s\nb3BlbnNzaC1rZXktdjEAAAAA\n' "$ed" "$priv" > "$src"
	out=$(keysFilter "$src" 2>&1) && st=0 || st=$?
	expectEq "private key refuses the file: $priv" "1 $src: holds a private key, nothing installed; keep only .pub lines on the card" "$st $out"
done
head -c 70000 /dev/zero | tr '\0' '#' > "$src"
out=$(keysFilter "$src" 2>&1) && st=0 || st=$?
expectEq "file over 64 KiB refused" "1 $src: larger than 65536 bytes, nothing installed" "$st $out"
rm -f "$src"
out=$(keysFilter "$src" 2>&1) && st=0 || st=$?
expectEq "missing file: status 1, quiet" "1 " "$st $out"
ln -s "$WORK/elsewhere" "$src"
echo "$ed" > "$WORK/elsewhere"
out=$(keysFilter "$src" 2>&1) && st=0 || st=$?
expectEq "symbolic link refused" "1 $src: not a regular file, nothing installed" "$st $out"
rm -f "$src"
out=$(keysFilter "$REPO/files/authorized_keys" 2>&1) && st=0 || st=$?
expectEq "the template passes and gives no key" "0 " "$st $out"

# keysAccount: uid, gid and home from a passwd(5) file.
pw=$WORK/passwd
printf 'root:*:0:0:Charlie &:/root:/bin/sh\nfreebsd:*:1001:1001:FreeBSD user:/home/freebsd:/bin/sh\n' > "$pw"
expectEq "account of freebsd" "1001 1001 /home/freebsd" "$(keysAccount freebsd "$pw")"
keysAccount nobody "$pw" > /dev/null && check fail "unknown user" || check ok "unknown user: status 1"
keysAccount freebsd "$WORK/none" > /dev/null && check fail "missing passwd" || check ok "missing passwd: status 1"

# keysInstall: .ssh 0700 and authorized_keys 0600 made, owned by the user.
mkdir -p "$home"
printf '%s me@laptop\n%s\n' "$ed" "$rsa" > "$list"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid") && st=0 || st=$?
expectEq "two keys added" "0 2" "$st $out"
expectEq "authorized_keys" "$ed me@laptop
$rsa" "$(cat "$home/.ssh/authorized_keys")"
expectEq ".ssh mode 700" 700 "$(modeOf "$home/.ssh")"
expectEq "authorized_keys mode 600" 600 "$(modeOf "$home/.ssh/authorized_keys")"
expectEq "owned by the user" "$myUid:$myGid" "$(stat -c %u:%g "$home/.ssh/authorized_keys" 2> /dev/null || stat -f %u:%g "$home/.ssh/authorized_keys")"
left=$(find "$home/.ssh" -mindepth 1 ! -name authorized_keys)
expectEq "no temporary file left" "" "$left"

# Merge: keys already there (also with options) stay, only new ones are added.
printf 'from="10.0.0.0/8" %s old\n# kept\n' "$ed" > "$home/.ssh/authorized_keys"
chmod 644 "$home/.ssh/authorized_keys"
chmod 755 "$home/.ssh"
printf '%s me@laptop\n%s\n' "$ed" "$ecd" > "$list"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid")
expectEq "one key new" 1 "$out"
expectEq "merged, existing lines first" "from=\"10.0.0.0/8\" $ed old
# kept
$ecd" "$(cat "$home/.ssh/authorized_keys")"
expectEq "mode set back to 600" 600 "$(modeOf "$home/.ssh/authorized_keys")"
expectEq ".ssh mode set back to 700" 700 "$(modeOf "$home/.ssh")"
printf '%s' "$rsa" > "$home/.ssh/authorized_keys"
printf '%s\n' "$ecd" > "$list"
keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" > /dev/null
expectEq "last line without a newline kept apart" "$rsa
$ecd" "$(cat "$home/.ssh/authorized_keys")"
before=$(ls -i "$home/.ssh/authorized_keys")
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid")
expectEq "nothing new: 0 and the file untouched" "0 $before" "$out $(ls -i "$home/.ssh/authorized_keys")"
: > "$list"
rm -rf "$home/.ssh"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid")
expectEq "no keys: 0" 0 "$out"
[ ! -e "$home/.ssh" ] && check ok "no keys: .ssh not made" || check fail "no keys: .ssh made"

# A step that fails leaves no temporary file and gives status 1.
printf '%s\n' "$ed" > "$list"
BIN=$WORK/bin
for tool in chown mv mktemp; do
	rm -rf "$BIN" "$home/.ssh"
	stub "$BIN" "$tool" 'exit 1'
	out=$(PATH=$BIN:$PATH keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2> /dev/null) && st=0 || st=$?
	expectEq "$tool fails: status 1" "1 " "$st $out"
	left=$(find "$home/.ssh" -mindepth 1 2> /dev/null)
	expectEq "$tool fails: nothing left in .ssh" "" "$left"
done
rm -rf "$BIN" "$home/.ssh"
stub "$BIN" chown 'case $2 in *.authorized_keys.*) exit 1 ;; esac'
out=$(PATH=$BIN:$PATH keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2> /dev/null) && st=0 || st=$?
expectEq "chown of the new file fails: status 1" "1 " "$st $out"
left=$(find "$home/.ssh" -mindepth 1)
expectEq "chown of the new file fails: temporary file removed" "" "$left"
rm -rf "$BIN" "$home/.ssh"
if [ "$myUid" != 0 ]; then
	chmod 500 "$home"
	out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2> /dev/null) && st=0 || st=$?
	expectEq "mkdir of .ssh fails: status 1" "1 " "$st $out"
	chmod 700 "$home"
fi

# Symbolic links at the destination are refused, never followed.
printf '%s\n' "$ed" > "$list"
mkdir -p "$WORK/target"
ln -s "$WORK/target" "$home/.ssh"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq ".ssh as a link refused" "1 $home/.ssh: not a directory, keys not installed" "$st $out"
[ ! -e "$WORK/target/authorized_keys" ] && check ok "link target untouched" || check fail "written through the link"
rm "$home/.ssh"
: > "$home/.ssh"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq ".ssh as a file refused" "1 $home/.ssh: not a directory, keys not installed" "$st $out"
rm "$home/.ssh"
mkdir -m 700 "$home/.ssh"
echo secret > "$WORK/target/file"
ln -s "$WORK/target/file" "$home/.ssh/authorized_keys"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq "authorized_keys as a link refused" "1 $home/.ssh/authorized_keys: not a regular file, keys not installed" "$st $out"
expectEq "link target untouched" secret "$(cat "$WORK/target/file")"
rm "$home/.ssh/authorized_keys"
mkdir "$home/.ssh/authorized_keys"
out=$(keysInstall "$(cat "$list")" "$home" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq "authorized_keys as a directory refused" "1 $home/.ssh/authorized_keys: not a regular file, keys not installed" "$st $out"
rm -rf "$home/.ssh"
out=$(keysInstall "$(cat "$list")" "$WORK/nohome" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq "missing home refused" "1 $WORK/nohome: no home directory, keys not installed" "$st $out"
ln -s "$home" "$WORK/linkhome"
out=$(keysInstall "$(cat "$list")" "$WORK/linkhome" "$myUid" "$myGid" 2>&1) && st=0 || st=$?
expectEq "home as a link refused" "1 $WORK/linkhome: no home directory, keys not installed" "$st $out"

# keysSetup: the three steps, one line for the boot log.
printf '%s me@laptop\n' "$ed" > "$src"
printf 'freebsd:*:%s:%s:FreeBSD user:%s:/bin/sh\n' "$myUid" "$myGid" "$home" > "$pw"
out=$(keysSetup "$src" freebsd "$pw") && st=0 || st=$?
expectEq "setup reports" "0 1 key(s) from $src added for freebsd" "$st $out"
expectIn "setup installs" "$home/.ssh/authorized_keys" "$ed me@laptop"
out=$(keysSetup "$src" nobody "$pw" 2>&1) && st=0 || st=$?
expectEq "setup for an unknown user" "1 no user nobody, keys not installed" "$st $out"
out=$(keysSetup "$REPO/files/authorized_keys" freebsd "$pw" 2>&1) && st=0 || st=$?
expectEq "setup with the template: quiet" "0 " "$st $out"
out=$(keysSetup "$WORK/none" freebsd "$pw" 2>&1) && st=0 || st=$?
expectEq "setup without the file: quiet" "0 " "$st $out"
printf 'freebsd:*:%s:%s:FreeBSD user:%s:/bin/sh\n' "$myUid" "$myGid" "$WORK/nohome" > "$WORK/passwd2"
out=$(keysSetup "$src" freebsd "$WORK/passwd2" 2>&1) && st=0 || st=$?
expectEq "setup without the home directory: status 1" "1 $WORK/nohome: no home directory, keys not installed" "$st $out"
head -c 70000 /dev/zero > "$WORK/big"
out=$(keysSetup "$WORK/big" freebsd "$pw" 2>&1) && st=0 || st=$?
expectEq "setup with a refused file: status 1" "1 $WORK/big: larger than 65536 bytes, nothing installed" "$st $out"

# rc script: a fake rc.subr runs start_cmd; paths point into WORK.
printf '%s\n' 'load_rc_config() { :; }' \
    'run_rc_command() { eval "$start_cmd"; }' > "$WORK/rc.subr"
sed -e "s#/etc/rc.subr#$WORK/rc.subr#" -e "s#/usr/local/share/freebsd-rpi/keys.sh#$REPO/files/rpi_keys.sh#" \
    "$REPO/files/rc.d/rpi_keys" > "$WORK/rpi_keys"
rm -rf "$home/.ssh"
printf '%s\n' "$rsa" > "$src"
out=$(rpi_keys_file=$src rpi_keys_passwd=$pw sh "$WORK/rpi_keys" start 2>&1) && st=0 || st=$?
expectEq "rc script reports" "0 rpi_keys: 1 key(s) from $src added for freebsd" "$st $out"
expectIn "rc script installs" "$home/.ssh/authorized_keys" "$rsa"
out=$(rpi_keys_file=$WORK/big rpi_keys_passwd=$pw sh "$WORK/rpi_keys" start 2>&1) && st=0 || st=$?
expectEq "rc script with a refused file: boot goes on" "0 rpi_keys: $WORK/big: larger than 65536 bytes, nothing installed" "$st $out"
expectIn "first boot only" "$REPO/files/rc.d/rpi_keys" "# KEYWORD: firstboot nojail"
expectIn "after the FAT partition is mounted, before sshd" "$REPO/files/rc.d/rpi_keys" "# REQUIRE: FILESYSTEMS"
expectIn "before sshd" "$REPO/files/rc.d/rpi_keys" "# BEFORE: sshd"
expectIn "enabled in the image" "$REPO/files/rc.conf" 'rpi_keys_enable="YES"'
grep -q '^[^#]*PermitRootLogin' "$REPO/files/rc.d/rpi_keys" "$REPO/files/rpi_keys.sh" && check fail "sshd settings touched" || check ok "sshd settings not touched"
finish
