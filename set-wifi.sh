#!/bin/bash
# Asks for the Wi-Fi network and its password, and stores the name and the WPA2 key made from them,
# encrypted, in group_vars/os/wifi.yml. The password itself isn't stored.
#   ./set-wifi.sh VAULT_PASSWORD_FILE
set -euo pipefail
vault=${1:?give the file with the vault password}
vault=$(cd "$(dirname "$vault")" && pwd)/$(basename "$vault")
[ -r "$vault" ] || { echo "can't read $vault" >&2; exit 1; }
cd "$(dirname "$0")"
umask 077
IFS= read -rp "Wi-Fi name (exactly as shown, case matters): " ssid
IFS= read -rsp "Wi-Fi password (not shown): " p1; echo
IFS= read -rsp "Again: " p2; echo
[ "$p1" = "$p2" ] || { echo "The passwords differ. Nothing saved." >&2; exit 1; }
new=$(mktemp)
trap 'rm -f "$new"' EXIT
printf '%s\0%s' "$ssid" "$p1" | python3 -I -c '
import hashlib, json, sys
ssid, pw = sys.stdin.buffer.read().split(b"\0")
if not 1 <= len(ssid) <= 32: sys.exit("The name must have 1 to 32 characters. Nothing saved.")
if not 8 <= len(pw) <= 63: sys.exit("The password must have 8 to 63 characters. Nothing saved.")
psk = hashlib.pbkdf2_hmac("sha1", pw, ssid, 4096, 32).hex()
print("vault_wifi: " + json.dumps({"ssid": ssid.decode(), "ssid_hex": ssid.hex(), "psk": psk}))
' | PYTHONWARNINGS=ignore ansible-vault encrypt --vault-password-file "$vault" > "$new" 2>/dev/null ||
  { echo "Nothing saved." >&2; exit 1; }
mv "$new" group_vars/os/wifi.yml
echo "Saved for \"$ssid\"."
