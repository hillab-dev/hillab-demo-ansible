#!/bin/bash
# Runs once, on the first boot: creates the admin user with its SSH key and password hash, and
# locks root, whose password in the published image is public. Safe to run again if it fails.
set -euo pipefail
d=/etc/lab-firstboot
user=$(cat $d/user)
id "$user" >/dev/null 2>&1 || useradd -m -s /bin/bash "$user"
usermod -aG sudo "$user"
usermod -p "$(cat $d/password-hash)" "$user"
install -d -m 0700 -o "$user" -g "$user" "/home/$user/.ssh"
install -m 0600 -o "$user" -g "$user" $d/authorized_keys "/home/$user/.ssh/authorized_keys"
passwd -l root >/dev/null
sync
rm -r $d
