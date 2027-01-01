#!/bin/bash
# Runs in a container without privileges or network. Takes /w/in.img.xz, writes /w/out.img.xz.
# Changes the image's root filesystem with debugfs, so nothing has to be mounted.
set -euo pipefail
cd /w
export HOME=/tmp
fpr=DF00FAF1C577104B50BF1D0093D6889F9F0E78D5
gpg -q --import add/armbian-signing-key.asc 2>/dev/null
gpg --status-fd 1 --verify in.img.xz.asc in.img.xz 2>/dev/null | grep -q "VALIDSIG .*$fpr" ||
  { echo "the image isn't signed by Armbian's key" >&2; exit 1; }

xz -dc -T0 in.img.xz > work.img
read -r start size < <(sfdisk -d work.img | sed -nE 's/.*start= *([0-9]+), *size= *([0-9]+).*/\1 \2/p')
[ "$(sfdisk -d work.img | grep -c 'start=')" = 1 ] || { echo "expected one partition" >&2; exit 1; }
dd if=work.img of=root.ext4 bs=1M iflag=skip_bytes,count_bytes skip=$((start * 512)) count=$((size * 512)) status=none

host=$(cat add/hostname)
debugfs -R "cat /etc/hosts" root.ext4 2>/dev/null | sed -E "s/orangepi3-lts/$host/g" > hosts.new
grep -q "$host" hosts.new

: > cmds
put() {  # file, path in the image, mode
  echo "rm $2"; echo "write $1 $2"
  echo "sif $2 mode 0100$3"; echo "sif $2 uid 0"; echo "sif $2 gid 0"
}
{
  put add/hostname /etc/hostname 644
  put hosts.new /etc/hosts 644
  put add/10-lab.conf /etc/ssh/sshd_config.d/10-lab.conf 644
  echo "mkdir /etc/lab-firstboot"
  echo "sif /etc/lab-firstboot mode 040700"
  for f in user password-hash authorized_keys run.sh; do put "add/$f" "/etc/lab-firstboot/$f" 600; done
  put add/lab-firstboot.service /etc/systemd/system/lab-firstboot.service 644
  echo "symlink /etc/systemd/system/multi-user.target.wants/lab-firstboot.service /etc/systemd/system/lab-firstboot.service"
  if grep -q psk= add/wifi.conf; then
    put add/wifi.conf /etc/wpa_supplicant/wpa_supplicant-wlan0.conf 600
    put add/10-lab-wifi.link /etc/systemd/network/10-lab-wifi.link 644
    put add/20-lab-wifi.network /etc/systemd/network/20-lab-wifi.network 644
    echo "symlink /etc/systemd/system/multi-user.target.wants/wpa_supplicant@wlan0.service /usr/lib/systemd/system/wpa_supplicant@.service"
  fi
  # no setup wizard, and no root login without a password on a screen or serial console
  echo "rm /root/.not_logged_in_yet"
  echo "rm /etc/systemd/system/getty@.service.d/override.conf"
  echo "rm /etc/systemd/system/serial-getty@.service.d/override.conf"
} > cmds
debugfs -w -f cmds root.ext4 > debugfs.log 2>&1
e2fsck -fn root.ext4 > fsck.log 2>&1 || { cat fsck.log >&2; exit 1; }

# debugfs doesn't fail when a command does, so check what is in the image
cat_() { debugfs -R "cat $1" root.ext4 2>/dev/null; }
gone() { ! debugfs -R "stat $1" root.ext4 2>&1 | grep -q Inode; }
[ "$(cat_ /etc/hostname)" = "$host" ]
for f in user password-hash authorized_keys run.sh; do cmp <(cat_ "/etc/lab-firstboot/$f") "add/$f"; done
cmp <(cat_ /etc/ssh/sshd_config.d/10-lab.conf) add/10-lab.conf
cmp <(cat_ /etc/systemd/system/lab-firstboot.service) add/lab-firstboot.service
debugfs -R "stat /etc/lab-firstboot" root.ext4 2>/dev/null | grep -q "Mode: *0700"
debugfs -R "stat /etc/lab-firstboot/password-hash" root.ext4 2>/dev/null | grep -q "Mode: *0600"
debugfs -R "stat /etc/systemd/system/multi-user.target.wants/lab-firstboot.service" root.ext4 2>/dev/null | grep -q symlink
if grep -q psk= add/wifi.conf; then
  cmp <(cat_ /etc/wpa_supplicant/wpa_supplicant-wlan0.conf) add/wifi.conf
  debugfs -R "stat /etc/wpa_supplicant/wpa_supplicant-wlan0.conf" root.ext4 2>/dev/null | grep -q "Mode: *0600"
  cmp <(cat_ /etc/systemd/network/10-lab-wifi.link) add/10-lab-wifi.link
  cmp <(cat_ /etc/systemd/network/20-lab-wifi.network) add/20-lab-wifi.network
  debugfs -R "stat /etc/systemd/system/multi-user.target.wants/wpa_supplicant@wlan0.service" root.ext4 2>/dev/null | grep -q symlink
  cat_ /usr/lib/systemd/system/wpa_supplicant@.service | grep -q wpa_supplicant-%I.conf
fi
gone /root/.not_logged_in_yet
gone /etc/systemd/system/getty@.service.d/override.conf
gone /etc/systemd/system/serial-getty@.service.d/override.conf

dd if=root.ext4 of=work.img bs=1M oflag=seek_bytes seek=$((start * 512)) conv=notrunc status=none
xz -T0 -3 -c work.img > out.img.xz.part
mv out.img.xz.part out.img.xz
rm -f work.img root.ext4 hosts.new cmds
