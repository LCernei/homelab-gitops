# Ansible: Debian containers host

OpenTofu creates VM 200 and Cloud-Init provides the initial `debian` SSH account and QEMU guest agent. Ansible is the repeatable, re-runnable configuration layer for the guest operating system. It installs NFS and container runtime prerequisites, Debian's standard kernel (needed for the Intel `i915` driver, which is absent from the current cloud kernel), enforces UID/GID 1000 for the NAS-backed app data, configures the four NFS automounts, installs the service mount dependency before runtime packages, and enables the runtime and Compose. After the first run that installs the standard kernel, reboot the VM manually; the playbook does not reboot it automatically.

## Prerequisites

- Ansible and OpenTofu come from the repository's devenv (`devenv.nix`; direnv loads it on `cd`, or use `devenv shell`). OpenTofu is from nixpkgs; ansible-core and ansible-lint are installed from PyPI into a project venv at the exact versions pinned in `devenv.nix` (nixpkgs lags behind), so bump those pins to update. Entering it installs the collections pinned in `ansible/requirements.yml` into `.devenv/state/ansible/collections` (via `ANSIBLE_COLLECTIONS_PATH`), and reinstalls them when the pin changes. Check with `ansible-galaxy collection list ansible.posix`.
- Create VM 200 with OpenTofu first. Cloud-Init installs and starts `qemu-guest-agent`; the `containers_ipv4` output selects the guest address in the configured LAN CIDR, not a loopback address.

From the repository root, run the host-management playbook in fish:

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-host.yml
```

The trailing comma makes the address a one-host Ansible inventory. This avoids hardcoding the guest IP in an inventory file. On first SSH connection, review the host key prompt. The playbook uses the `debian` account and privilege escalation.

`containers-host.yml` manages the VM: apt packages, Docker and Compose installation, NFS mounts, the Docker mount guard, service accounts, and systemd services. Rerun it after changing host settings. Membership in the `docker` group grants root-equivalent access; the playbook adds `debian` to that group so Compose can run without `sudo`. It also gives both the rootful Docker daemon and containerd the `debian` supplementary group (GID 1000), allowing the runtime processes that access NFS bind mounts to use the existing group permissions under root squashing. On an already running VM, restart `containerd` after the playbook adds or changes its drop-in; systemd reloads the definition but does not update the running process. This may briefly affect Docker's ability to manage containers.

## Komodo bootstrap, shared checkout, and secrets

The target runtime paths are centralized in [`vars/containers.yml`](vars/containers.yml): `containers_bootstrap_path` is `/home/debian/bootstrap`, with Komodo under `komodo/` and Dockge under `dockge/`; one shared app checkout lives at `/home/debian/homelab-gitops`. The Ansible controller retains its own checkout and encrypted Vault. The VM does not need a manually cloned repository before bootstrap. See the [layout and migration guide](../docs/komodo-layout.md) for the full sequence and Komodo UI settings.

Periphery's repository base is explicitly `/home/debian`, so the former `/home/debian/komodo/repos` folder is unnecessary. No playbook deletes that old folder; after recreating Periphery, `rmdir` can remove it if empty.

After the host playbook, prepare the standalone bootstrap from the controller:

```fish
ansible-playbook -i "$containers_ip," ansible/containers-bootstrap.yml --ask-vault-pass
```

This copies first-level manager `compose.yaml` and `.env.example` files from the controller's `bootstrap/` folder to `/home/debian/bootstrap/`, including Komodo and Dockge. Only definition/example files are copied; local runtime files and secrets are excluded, and existing VM runtime files are not deleted. For each manager with an `.env.example`, it generates a mode `0600` `.env` from `containers_secrets.<manager>`. Docker creates the runtime bind directories at startup; Komodo's `init-permissions` service sets key/backup ownership and modes, and Mongo initializes database ownership. Komodo's credential mapping remains `containers_secrets.komodo`. Manager and app environments use the same Vault-to-`.env` task without service-specific overrides. Komodo Compose provides default paths and mounts the checkout parent into Periphery at the same host path. That parent must already exist when starting Periphery. It does not create or replace the checkout. It does not start containers, move data, clone Git, or need the shared VM checkout. On an existing installation, the user must migrate the stopped Komodo database and keys before starting this bootstrap copy. Subsequent bootstrap updates are copied from the controller's current revision; the running bootstrap is not automatically replaced by a Komodo Repo pull.

After verifying any migrated data, start Komodo on the VM:

```sh
cd /home/debian/bootstrap/komodo
docker compose up --exit-code-from init-permissions init-permissions
docker compose up -d
```

For an existing checkout, stop the old app stacks and Periphery and rename it to `homelab-gitops.bak` before recreating Periphery with its parent-directory mount and cloning the replacement. Keep the backup until restored app data is verified.

In Komodo, create one Repo resource for `LCernei/homelab-gitops` on Server `containers`, branch `master`, with explicit Path `/home/debian/homelab-gitops`. Use a fine-grained HTTPS GitHub token limited to this private repository with `Contents: Read-only`, stored in Komodo's Git account settings. Do not embed it in a repository URL. Link app Stacks to that Repo rather than creating separate clones. Do not delete/reclone the shared checkout or clean ignored files; it contains local app data beside the Compose files.

Once Komodo has cloned the shared checkout, prepare app secrets from the controller:

```fish
ansible-playbook -i "$containers_ip," ansible/containers-apps.yml --ask-vault-pass
```

This ensures the shared Docker bridge `ingress` exists, verifies available `.env.example` keys against their Vault mappings, and writes mode `0600` app `.env` files. It discovers only `containers/`; manager definitions under `bootstrap/` are outside app discovery. The bootstrap playbook generates manager environments from each discovered `.env.example` and its matching Vault mapping. It does not create app data directories or deploy stacks. Both playbooks use the same `tasks/compose-env.yml` validation/template task file.

Keep each Komodo Stack's Environment field empty so it leaves Ansible's `.env` in place. Use the app's `containers/<service>` run directory in the linked Repo and preserve the existing Compose project name. Ignore `init-permissions` when checking app health. Restore configs and verify mounts before deploying. For CWA, Jellyfin, qBittorrent, and TREK, `docker compose run --rm init-permissions` from the app directory prepares local bind directories; Mongo initializes its own database-directory ownership. Newt's generated `.env` supplies the existing `ingress` network configuration. No host mount dependency is removed by this layout change.

Create the controller-side encrypted variables file with `ansible-vault create ansible/vault/containers-secrets.yml`; edit it later with `ansible-vault edit ansible/vault/containers-secrets.yml`. The real Vault file is Git-ignored; only [`vault/containers-secrets.yml.example`](vault/containers-secrets.yml.example) is tracked. Existing service mapping names remain unchanged. Every active `KEY=` in a service example must have a matching Vault key. Never save a plaintext Vault copy in the repository.

Keep the Vault password separately in a password manager and back up the encrypted file and password. Enter it interactively with `--ask-vault-pass`. The user reports storing both in Bitwarden. Ansible path variables select where files are prepared and backed up; they do not rewrite Compose paths. If changing the default layout, also adjust the Compose paths to match.

## Manual app-state backup

`containers-backup.yml` uses standard `rsync` and Ansible tasks to copy local app state directly to the existing NAS folders. There is no custom Python helper, archive format, staging directory, or dated backup tree.

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-backup.yml
```

Run after restoring and verifying the local app configs. The VM needs `rsync` (included in the host playbook prerequisites), Docker, and the existing NFS mount. The default checkout is `/home/debian/homelab-gitops`; Manager state is read from `/home/debian/bootstrap/komodo/{keys,backups}` and `/home/debian/bootstrap/dockge/data`. Override `containers_repo_path` and `containers_bootstrap_path` for a different layout. No Vault password is needed.

| Local source | NAS destination |
|---|---|
| `<shared-checkout>/containers/cwa/config/` | `/mnt/data/containers/cwa/config/` |
| `<shared-checkout>/containers/jellyfin/config/` | `/mnt/data/containers/jellyfin/config/` |
| `<shared-checkout>/containers/qbittorrent/config/` | `/mnt/data/containers/qbittorrent/config/` |
| `<shared-checkout>/containers/trek/state/` (when present) | `/mnt/data/containers/trek/state/` |
| `/home/debian/bootstrap/komodo/keys/` (when present) | `/mnt/data/containers/komodo/keys/` |
| `/home/debian/bootstrap/komodo/backups/` (when present) | `/mnt/data/containers/komodo/backups/` |
| `/home/debian/bootstrap/dockge/data/` (when present) | `/mnt/data/containers/dockge/data/` |

Backup app directories and their copied subfolders explicitly require numeric owner/group `1000:1000`. TrueNAS calls this user `homelab`; Debian calls it `debian`. If an existing destination is owned by another UID and NFS denies ownership changes, correct that destination on TrueNAS before rerunning; the playbook does not bypass NFS permissions.

The playbook verifies the exact NFS export before writing. Mount access and inspection run as `debian` to respect root squashing; JSON output from `findmnt` is filtered to NFS at the exact mountpoint so an overlaid systemd automount does not confuse the check. For each app, it records running containers, gracefully stops them, copies the folder, then attempts to restart those containers in an Ansible `always` block even when copying fails. Apps remain stopped for the NAS transfer duration. Already stopped or absent containers stay stopped. Paused/restarting containers and forced stops (exit code 137) cause failure. A lost SSH connection, VM crash, or process kill can prevent cleanup; check app status after an interrupted run. Run only one backup at a time, without concurrent deployments.

Rsync runs as `debian`, respecting NFS root squashing, with archive mode and ownership/group preservation disabled. Files must be readable by that account; new NAS files belong to it. Source file permissions, timestamps, and symlinks are preserved. Existing matching files are updated; `--delete-delay --delete-excluded` removes destination-only files, including previously copied excluded files, within each listed app config/keys folder. Deletions are delayed until the end of the transfer. Sibling folders such as CWA ingest and Komodo database backups are outside that deletion scope. **These copies update the old NAS migration configs in place.** A failed run may leave a mix of old and new files: rerun successfully before treating the destination as current. No whole-folder atomic publication or backup history is provided. Enable NAS snapshots separately for historical recovery.

Only the listed folders are copied. Jellyfin `config/data/trickplay` is excluded; its cache is outside the copied folder. Previously copied excluded Trickplay files inside the Jellyfin config destination are removed. CWA ingest is intentionally excluded from backups; media, raw MongoDB directories, and Compose `.env` files are not copied. TREK's `state` folder contains its database, generated encryption material, and uploads; it is copied as one unit with TREK stopped. Its backup entry is optional until the state directory exists. Keep the Ansible Vault backup because it contains TREK's stable encryption key and initial administrator credentials. Komodo database dumps are written to local `/home/debian/bootstrap/komodo/backups/` beside its bootstrap Compose file; the mirror now copies existing files to `/mnt/data/containers/komodo/backups/`. It does not generate database dumps; verify a usable dump exists before relying on this backup. Dockge data is optional and is copied with Dockge stopped. Back up the encrypted Vault separately and recreate `.env` files through `containers-apps.yml`.

For a manual equivalent on the VM, after stopping CWA safely:

```sh
rsync -a --no-owner --no-group --delete-delay --delete-excluded -- /home/debian/homelab-gitops/containers/cwa/config/ /mnt/data/containers/cwa/config/
```

Run this as `debian` and verify the NAS mount first; the playbook handles those checks and stop/restart steps. For restore, stop the app and copy its NAS config contents into a fresh local config directory with the correct ownership before restarting. Restore environment files from Vault and Komodo's database separately. The user reported a successful manual backup run on 2026-11-12 after the mount-check fixes. The user also reports a successful manual app-config restore by copying files back; the specific app and commands were not recorded. Optional Komodo key/database recovery remains unverified. Vault and its password are backed up in Bitwarden (user-reported).

Offline validation:

```sh
ansible-playbook -i localhost, ansible/containers-bootstrap.yml --syntax-check
ansible-playbook -i localhost, ansible/containers-apps.yml --syntax-check
ansible-playbook -i localhost, ansible/containers-backup.yml --syntax-check
```

`--check` is rejected because it cannot establish config consistency.
