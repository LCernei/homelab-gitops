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

`containers-host.yml` manages the VM: apt packages, Docker and Compose installation, NFS mounts, the Docker mount guard, service accounts, and systemd services. Rerun it after changing host settings. Membership in the `docker` group grants root-equivalent access; the playbook adds `debian` to that group so Compose can run without `sudo`. It also gives both the rootful Docker daemon and containerd the `debian` supplementary group (GID 1000), allowing the runtime processes that access NFS bind mounts to use the existing group permissions under root squashing. On an already running VM, restart `containerd` after the playbook adds or changes its drop-in; systemd reloads the definition but does not update the running process. This may briefly affect Docker's ability to manage containers.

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

`containers-apps.yml` ensures the shared Docker bridge network `ingress` exists, then handles Vault-backed environment files. Run it after the host playbook and after the VM checkout exists:

```fish
ansible-playbook -i "$containers_ip," ansible/containers-apps.yml --ask-vault-pass
```

This playbook does not create app directories or start/restart Compose stacks. Komodo's init service prepares local `./keys` and `./backups` beside its Compose file. It creates `ingress` as a bridge network if missing, and fails if a network with that name already exists with a different driver. CWA, Jellyfin, qBittorrent, and Komodo use one-shot Alpine permission services: Docker creates missing bind-source directories for those services, then they set ownership before app startup. Mongo's own image handles its database directory ownership. To create and prepare a stack's paths without starting the app, run `docker compose run --rm init-permissions` from that stack's directory. Compose paths such as `./config` resolve from the Compose file's directory, not the shell's current directory. The runtime directories are ignored by Git; do not remove them while cleaning or recloning the checkout. This playbook discovers the first-level Compose folders in the VM checkout, checks each available `.env.example` against the matching Vault mapping, and writes mode `0600` `.env` files beside examples. A folder without `.env.example` needs no Vault mapping. Start stacks manually after verifying `/mnt/data/containers` is mounted and contains the expected app data.

Create the encrypted variables file on the Ansible controller with `ansible-vault create ansible/vault/containers-secrets.yml`. This real Vault file is git-ignored; only the placeholder structure in [`vault/containers-secrets.yml.example`](vault/containers-secrets.yml.example) is tracked. A `.env.example` is optional for each first-level Compose folder. If present, add a non-empty mapping for that folder under `containers_secrets`; Ansible ignores blank and commented rows, then checks that every active `KEY=` entry in the example has a matching Vault key. It writes `.env` only for folders with an example. Each Compose file must reference the variables it needs. Use `ansible-vault edit` to change the encrypted file later. Never save an unencrypted copy in the repository.

Keep the Vault password in a password manager or another secure location separate from Git and the VM. Back up the git-ignored encrypted Vault file and its password separately; the password is required to recover the encrypted values. Enter it interactively with `--ask-vault-pass`, not in shell history or a command argument. The generated `.env` files are ignored by Git and can be recreated by rerunning `containers-apps.yml` after a VM rebuild.

## Manual app-state backup

`containers-backup.yml` uses standard `rsync` and Ansible tasks to copy local app state directly to the existing NAS folders. There is no custom Python helper, archive format, staging directory, or dated backup tree.

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-backup.yml
```

Run after restoring and verifying the local app configs. The VM needs `rsync` (included in the host playbook prerequisites), Docker, and the existing NFS mount. The default checkout is `/home/debian/homelab-gitops`; override with `-e containers_repo_path=/absolute/path` when needed. No Vault password is needed.

| Local folder relative to the VM checkout | NAS destination |
|---|---|
| `containers/cwa/config/` | `/mnt/data/containers/cwa/config/` |
| `containers/jellyfin/config/` | `/mnt/data/containers/jellyfin/config/` |
| `containers/qbittorrent/config/` | `/mnt/data/containers/qbittorrent/config/` |
| `containers/komodo/keys/` (when present) | `/mnt/data/containers/komodo/keys/` |

The playbook verifies the exact NFS export before writing. Mount access and inspection run as `debian` to respect root squashing; JSON output from `findmnt` is filtered to NFS at the exact mountpoint so an overlaid systemd automount does not confuse the check. For each app, it records running containers, gracefully stops them, copies the folder, then attempts to restart those containers in an Ansible `always` block even when copying fails. Apps remain stopped for the NAS transfer duration. Already stopped or absent containers stay stopped. Paused/restarting containers and forced stops (exit code 137) cause failure. A lost SSH connection, VM crash, or process kill can prevent cleanup; check app status after an interrupted run. Run only one backup at a time, without concurrent deployments.

Rsync runs as `debian`, respecting NFS root squashing, with archive mode and ownership/group preservation disabled. Files must be readable by that account; new NAS files belong to it. Source file permissions, timestamps, and symlinks are preserved. Existing matching files are updated; `--delete-delay --delete-excluded` removes destination-only files, including previously copied excluded files, within each listed app config/keys folder. Deletions are delayed until the end of the transfer. Sibling folders such as CWA ingest and Komodo database backups are outside that deletion scope. **These copies update the old NAS migration configs in place.** A failed run may leave a mix of old and new files: rerun successfully before treating the destination as current. No whole-folder atomic publication or backup history is provided. Enable NAS snapshots separately for historical recovery.

Only the listed folders are copied. Jellyfin `config/data/trickplay` is excluded; its cache is outside the copied folder. Previously copied excluded Trickplay files inside the Jellyfin config destination are removed. CWA ingest is intentionally excluded from backups; media, raw MongoDB directories, and Compose `.env` files are not copied. Komodo database dumps are written to local `containers/komodo/backups/` beside its Compose file; they are not copied by this mirror playbook and need a separate off-VM copy for recovery. Back up the encrypted Vault separately and recreate `.env` files through `containers-apps.yml`.

For a manual equivalent on the VM, after stopping CWA safely:

```sh
rsync -a --no-owner --no-group --delete-delay --delete-excluded -- /home/debian/homelab-gitops/containers/cwa/config/ /mnt/data/containers/cwa/config/
```

Run this as `debian` and verify the NAS mount first; the playbook handles those checks and stop/restart steps. For restore, stop the app and copy its NAS config contents into a fresh local config directory with the correct ownership before restarting. Restore environment files from Vault and Komodo's database separately. The user reported a successful manual backup run on 2026-11-12 after the mount-check fixes. The user also reports a successful manual app-config restore by copying files back; the specific app and commands were not recorded. Optional Komodo key/database recovery remains unverified. Vault and its password are backed up in Bitwarden (user-reported).

Offline validation:

```sh
ansible-playbook -i localhost, ansible/containers-backup.yml --syntax-check
```

`--check` is rejected because it cannot establish config consistency.
