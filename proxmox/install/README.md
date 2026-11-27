# Unattended Proxmox VE install

Builds a Proxmox VE installer ISO that installs node `pve` (`pve.<domain>`) without prompts, then hands over to [OpenTofu](../tofu/README.md). Part of the [reinstall plan](../../docs/proxmox-reinstall-plan.md).

| File | Purpose |
|---|---|
| [`answer.toml`](answer.toml) | Answer-file template: single-disk ZFS on the internal NVMe (matched by model; systemd-boot, ARC capped at 2 GiB), static address, time zone, root SSH key. `@NAME@` placeholders are filled at build time. |
| [`first-boot.sh`](first-boot.sh) | Runs once after the first boot: blacklists `i915`/`xe` and binds the iGPU (`8086:46d4`) to `vfio-pci` for VM 200, effective after the next reboot; creates `tofu@pve` (Administrator on `/`) and its API token `tofu@pve!tofu`, written to `/root/tofu-token.json` (mode 600). |
| [`build-iso.sh`](build-iso.sh) | Renders the answer file from `homelab-secrets`, validates it, embeds it and the first-boot script into the ISO. |

Everything else (repositories, DNS, bridge, storage, mappings, guests) is OpenTofu's job, not the installer's.

## Secrets and inputs

- `homelab-secrets/network.json`: `pve_address`, `lan_cidr` (prefix), `gateway`, `dns_server`, `domain`.
- `homelab-secrets/proxmox.yaml` (SOPS, admin key only): `root_password_hash`. Create it once:

  ```sh
  mkpasswd -m yescrypt          # prompts for the root password; prints $y$...
  cd ../homelab-secrets && sops proxmox.yaml   # sops finds .sops.yaml from the current directory
  # root_password_hash: "$y$..."
  ```

  Keep the root password itself in Bitwarden. It is needed for the web UI as `root@pam` and the console.
- Name: node `pve`, FQDN `pve.<domain>`, with `domain` from `network.json` (OpenTofu reads the same key for the node DNS search domain). It resolves only on the host until a DNS record exists (router or Technitium); use the IP address from the laptop until then.

## Build

Download the current Proxmox VE 9 ISO from <https://www.proxmox.com/en/downloads> and check its SHA256 against the published checksum. Then, from the repo root in the devenv shell (it provides `proxmox-auto-install-assistant`, `sops` and `mkpasswd`):

```sh
proxmox/install/build-iso.sh ~/Downloads/proxmox-ve_9.x-y.iso
```

The output goes to `proxmox/install/build/` (git-ignored, mode 700): the rendered `answer.toml` and `<name>-auto.iso`. Both contain the root password hash: don't commit or share them, and delete them after the install. Write the ISO to a USB stick, for example `sudo dd if=... of=/dev/sdX bs=4M conv=fsync status=progress`, after checking the device with `lsblk`.

## Install

1. Shut down all guests (only for a live host; the current host is already down).
2. Boot the stick with the one-time boot menu (F7). Choose **Automated Installation** if the menu does not start it. It **wipes the NVMe**.
3. Wait for the reboot. The first-boot hook runs after PVE is fully up. Reboot the host once more before VM 200 starts, so the iGPU comes up on `vfio-pci` (check with `lspci -nnk -s 00:02.0`).
4. From the laptop: `ssh root@<pve-address>` must work with the laptop key, and the web UI must answer on `https://<pve-address>:8006/`.
5. Copy the token into `homelab-secrets` without printing it, then delete it on the host:

   ```sh
   token="$(ssh root@<pve-address> 'jq -r ".\"full-tokenid\" + \"=\" + .value" /root/tofu-token.json')"
   sops set ../homelab-secrets/proxmox.yaml '["TF_VAR_proxmox_api_token"]' "\"${token}\""
   unset token
   ssh root@<pve-address> rm /root/tofu-token.json
   ```

   If `jq` is not on the host, read the file once over SSH and enter it with `sops` instead. If the file is missing, look for the hook's output with `journalctl -b | grep -i first-boot`, then run it by hand: `ssh root@<pve-address> bash -s < proxmox/install/first-boot.sh`. It is idempotent, but it writes a token file only when it creates the token. If the token already exists and its secret is lost, delete it with `pveum user token remove tofu@pve tofu` and run the script again.
6. Continue with the [OpenTofu first plan](../tofu/README.md#after-a-reinstall).

The automated install has not been tested yet (no nested-VM dry run). `validate-answer` passed for the template with placeholder values.
