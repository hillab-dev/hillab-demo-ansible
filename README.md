# HIL Lab demo: a bench host from a blank SD card, with Ansible

An Orange Pi 3 LTS with an ESP32-S3-DevKitC on its USB port becomes a [HIL Lab](https://hillab.run)
station. Nothing is typed on the board itself, and it needs no screen or keyboard.

| Step | Playbook | Where it is |
| --- | --- | --- |
| Prepare the card | `image.yml` | here |
| Set up the operating system: updates, SSH, Wi-Fi, firewall, Tailscale | `os.yml` | here |
| Make it a bench host | `bench.yml` | [`hillab`](https://github.com/hillab-dev/hillab/tree/main/examples/ansible) |

The HIL Lab playbooks are only in `hillab`, and [Using Ansible](https://hillab.run/docs/ansible/)
documents them. This repo shows what comes before them.

## What you need

- An Orange Pi 3 LTS, a microSD card and a program that writes it, such as balenaEtcher.
- An ESP32-S3-DevKitC. **The canary overwrites its firmware.**
- A HIL Lab coordinator that you already run.
- A Linux machine with Docker, reachable over SSH, to build the image on. It can be the
  coordinator's machine.
- Ansible on your own computer, and a Tailscale account.

Tested on an Orange Pi 3 LTS v1.4 with Armbian 26.11.11 (Debian 13), over Wi-Fi. Other boards are
untested: `image.yml` expects an image with one partition.

## Set up your files

Clone this repo and `hillab` side by side. Then, in this repo:

1. `cp inventory.example.yml inventory.yml`, and change the addresses, users and versions.
2. `cp ~/.ssh/id_ed25519.pub files/authorized_keys`: the key you'll log in with.
3. Choose a password for `sudo` on the board, and make its hash with
   `ssh YOU@BUILDER -t openssl passwd -6`. Then `mkdir -p group_vars/os` and
   `ansible-vault create group_vars/os/vault.yml`:

   ```yaml
   vault_admin_password: ...
   vault_admin_password_hash: "$6$..."
   ```

4. For Wi-Fi: `./set-wifi.sh VAULT_PASSWORD_FILE`, with your vault password in a file outside the
   repo. The network must accept WPA2. Without this step the board only uses Ethernet.

`inventory.yml`, `group_vars/` and `files/authorized_keys` are in `.gitignore`.

## Card and operating system

1. `ansible-playbook image.yml --ask-vault-pass` downloads Armbian's image, checks its signature,
   adds your user and key, and saves `images/opi3.img.xz`.
2. Write it to the card, put the card in the board and power it on. The first boot takes a few
   minutes.
3. Find the board's address in your router's list of devices, then run
   `ansible-playbook os.yml --ask-vault-pass -e ansible_host=ADDRESS`.
   It prints a Tailscale link: approve it in the browser, and the playbook goes on.
4. From then on, `ansible-playbook os.yml --ask-vault-pass` reaches it over Tailscale.

The image holds the hash of your password and your Wi-Fi key, so don't share it.

## HIL Lab

1. Plug in the ESP32-S3. Put its port from `ls /dev/serial/by-id/` in
   `lab/opi-bench/stations.yaml`.
2. On the coordinator, make a token: `hil token create opi3 --scope agent --lab opi-bench`.
3. `mkdir -p group_vars/bench`, then `ansible-vault create group_vars/bench/vault.yml`:

   ```yaml
   vault_hillab_agent_tokens:
     opi3: hlt_...
   ```

4. Run HIL Lab's playbook with this inventory:

   ```sh
   ansible-playbook -i inventory.yml ../hillab/examples/ansible/bench.yml --ask-vault-pass
   ```

## Check it

On the board, [`hil lab check`](https://hillab.run/docs/bench-guide/#check-the-bench) flashes the
canary and waits for its `demo> ` prompt. To update the board once it takes jobs, use `maintain.yml`
from `hillab` the same way as `bench.yml`: it drains the station first. `os.yml` may reboot without
draining.
