# Ansible: Debian containers host

OpenTofu creates VM 200 and Cloud-Init provides the initial `debian` SSH account and QEMU guest agent. Ansible is the repeatable, re-runnable configuration layer for the guest operating system. It installs NFS and container runtime prerequisites, Debian's standard kernel (needed for the Intel `i915` driver, which is absent from the current cloud kernel), enforces UID/GID 1000 for the NAS-backed app data, configures the four NFS automounts, installs the service mount dependency before runtime packages, and enables the runtime and Compose. After the first run that installs the standard kernel, reboot the VM manually; the playbook does not reboot it automatically.

## Prerequisites

- Ansible Community 14.6.0 is already installed on the laptop, so no Ansible installation is needed. Check whether the pinned `ansible.posix` collection is available with `ansible-galaxy collection list ansible.posix`; install the repository version if needed with `ansible-galaxy collection install -r ansible/requirements.yml`.
- Create VM 200 with OpenTofu first. Cloud-Init installs and starts `qemu-guest-agent`; the `containers_ipv4` output selects the guest address in the configured LAN CIDR, not a loopback address.

From the repository root, run the host-management playbook in fish:

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-host.yml
```

The trailing comma makes the address a one-host Ansible inventory. This avoids hardcoding the guest IP in an inventory file. On first SSH connection, review the host key prompt. The playbook uses the `debian` account and privilege escalation.

`containers-host.yml` manages the VM: apt packages, Docker and Compose installation, NFS mounts, the Docker mount guard, service accounts, and systemd services. Rerun it after changing host settings. Membership in the `docker` group grants root-equivalent access; the playbook adds `debian` to that group so Compose can run without `sudo`.

## Compose checkout and secrets

Clone the repository on the VM at `/home/debian/homelab-gitops` before running the app-configuration playbook. Keep the checkout separate from `/mnt/data/containers`, which holds persistent service data. Git is installed by the host playbook. Compose definitions remain under `containers/` in the checkout. Start or update a stack from its directory after verifying its app data and NAS mounts, for example:

```sh
cd /home/debian/homelab-gitops/containers/cwa
docker compose up -d
```

The GitHub repository is private. Clone it over HTTPS so Git prompts for credentials:

```sh
git clone https://github.com/LCernei/homelab-gitops.git /home/debian/homelab-gitops
```

Use a fine-grained GitHub token as the password, limited to this repository with `Contents: Read-only` and an expiration. Enter it at Git's password prompt; do not put it in the URL or save it in `.git-credentials`. Later pulls will prompt again. Use a separate token for Komodo so either credential can be revoked independently.

## App configuration and secrets

`containers-apps.yml` handles Vault-backed environment files. Run it after the host playbook and after the VM checkout exists:

```fish
ansible-playbook -i "$containers_ip," ansible/containers-apps.yml --ask-vault-pass
```

This playbook does not start or restart Compose stacks. It discovers the first-level Compose folders in the VM checkout, checks each available `.env.example` against the matching Vault mapping, and writes mode `0600` `.env` files beside examples. A folder without `.env.example` needs no Vault mapping. Start stacks manually after verifying `/mnt/data/containers` is mounted and contains the expected app data.

Create the encrypted variables file on the Ansible controller with `ansible-vault create ansible/vault/containers-secrets.yml`. This real Vault file is git-ignored; only the placeholder structure in [`vault/containers-secrets.yml.example`](vault/containers-secrets.yml.example) is tracked. A `.env.example` is optional for each first-level Compose folder. If present, add a non-empty mapping for that folder under `containers_secrets`; Ansible ignores blank and commented rows, then checks that every active `KEY=` entry in the example has a matching Vault key. It writes `.env` only for folders with an example. Each Compose file must reference the variables it needs. Use `ansible-vault edit` to change the encrypted file later. Never save an unencrypted copy in the repository.

Keep the Vault password in a password manager or another secure location separate from Git and the VM. Back up the git-ignored encrypted Vault file and its password separately; the password is required to recover the encrypted values. Enter it interactively with `--ask-vault-pass`, not in shell history or a command argument. The generated `.env` files are ignored by Git and can be recreated by rerunning `containers-apps.yml` after a VM rebuild.
