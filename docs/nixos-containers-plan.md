# Plan: rebuild the containers VM on NixOS

Status: **planned** (2026-11-27). Runs together with the [Proxmox reinstall plan](proxmox-reinstall-plan.md): Phases 0–1 here come before the host wipe, Phase 3 runs on the reinstalled host. Nothing in this document is deployed. Live state stays as described in the [inventory](inventory.md) until a phase is marked done.

## Goals

- Replace cloud-init + Ansible on VM 200 with one declarative NixOS configuration in this repository.
- Keep Komodo as the app deployment tool (for now); Nix manages the host and bootstraps Komodo.
- Separate code from data: Compose files come from Git, app state lives on a dedicated data disk.
- Make the repository public. Secrets live encrypted (SOPS + age) in a **separate private repository**.
- Replace manual rsync mirrors with real backups (restic for app data; no whole-VM backups, the VM is rebuilt from the flake).
- Pinned image versions with reviewed updates (Renovate).

## Decisions

| Topic | Decision |
|---|---|
| Host OS | NixOS, latest stable release branch, flake in this repo |
| Deployment of the host | `nixos-rebuild switch --flake .#containers --target-host …` from the laptop |
| Initial install | `nixos-anywhere` + `disko`, from the existing Debian cloud image booted by OpenTofu |
| App deployment | Komodo (Core, MongoDB, Periphery), started by a Nix-managed systemd unit |
| Apps in scope | CWA, Jellyfin, qBittorrent, Newt |
| Out of scope | **TREK (dropped)**, Dockge (removed), Pangolin (separate host, unchanged) |
| Secrets | `sops-nix`; encrypted files in private repo `homelab-secrets`, consumed as a non-flake input |
| App data | `/srv/appdata/<app>` on a second virtual disk (`scsi1`), ext4, label `appdata` |
| Media | Unchanged NFSv4.2 mounts from TrueNAS under `/mnt/data/media/*` |
| Backups | `services.restic.backups` of `/srv/appdata` to TrueNAS; no PBS (user decision 2026-11-27) |
| Image updates | Pinned tags in Compose, Renovate PRs on the public repo |

## Target layout

### Repositories

```text
homelab-gitops/            (public)
├── flake.nix              # inputs: nixpkgs, disko, sops-nix, secrets (private, flake = false)
├── flake.lock             # pins the private repo by URL + rev; contains no secret material
├── nixos/
│   ├── hosts/containers/  # configuration.nix, disko.nix, hardware.nix
│   └── modules/           # docker.nix, nas-mounts.nix, komodo.nix, backups.nix, users.nix
├── containers/<app>/compose.yaml   # apps, plus komodo/ (started by Nix, not a Stack)
├── renovate.json
├── proxmox/tofu/  truenas/tofu/  docs/

homelab-secrets/           (private)
├── .sops.yaml             # creation rules: admin age key + containers host age key
├── network.json           # plaintext, not secret but not public: LAN addresses, VM MACs
├── containers.yaml        # Komodo DB/admin passwords, Komodo keys, Newt, CWA Hardcover token
└── bootstrap.yaml         # containers SSH host key, encrypted to the admin key only
```

Flake input: `secrets = { url = "git+ssh://git@github.com/<owner>/homelab-secrets.git"; flake = false; };`.
Public files use placeholders for addresses (`<nas-address>` …). OpenTofu reads `network.json` from the sibling checkout (`*/tofu/network.tf`); the NixOS config reads it from the `secrets` input (`builtins.fromJSON`), for example the NFS server address.
GitHub Actions in the public repo cannot fetch this input, so any CI must not evaluate it, or must use a read-only deploy key.

### Age keys

- **Admin key:** on the laptop (`~/.config/sops/age/keys.txt`), backed up in Bitwarden.
- **Host key:** derived from the VM's SSH ed25519 host key (`ssh-to-age`). The host key is pre-generated once, stored encrypted in `bootstrap.yaml`, and copied in during install (`nixos-anywhere --extra-files`). Rebuilding the VM keeps the same age identity, so secrets need no re-encryption.

### On the VM

```text
/srv/                         # data disk, label "appdata", not managed by disko
├── appdata/
│   ├── cwa/{config,ingest}
│   ├── jellyfin/{config,cache}
│   ├── qbittorrent/config
│   └── komodo/{mongo,keys,backups}
└── komodo/                   # PERIPHERY_ROOT_DIRECTORY: repo clones, stack run dirs
/run/secrets/                 # sops-nix output: komodo.env, newt.env, cwa.env (root, 0400)
/mnt/data/media/{movies,books,documents}   # NFS automounts
```

## Host configuration (NixOS)

- **VM hardware (OpenTofu):** keep q35/host CPU/iGPU mapping/MAC; add `scsi1` data disk (`discard`, `ssd`, `iothread`); switch to `virtio-scsi-single`; tags `nixos`. Remove the Debian cloud-init snippet after install, or keep it only as the install bootstrap.
- **Disks:** `disko` declares **only** the OS disk. The data disk is formatted once by hand and mounted with `fileSystems."/srv"` by label. A reinstall then never formats app data.
- **Users:** service user/group `homelab` 1000:1000 (matches the TrueNAS Mapall), admin user with SSH keys only, no passwords. `PermitRootLogin prohibit-password` for `--target-host` deploys.
- **NFS:** `fileSystems` entries with `x-systemd.automount`, `_netdev`, NFSv4.2 for the media exports.
- **Mount guard (data-safety requirement):** `systemd.services.docker.unitConfig.RequiresMountsFor` lists `/srv` and every required NFS path. This replaces `docker.service.d/10-nas-media.conf` with the same behavior: Docker stays down if a required mount is missing.
- **Root-squashed NFS:** `SupplementaryGroups = [ "homelab" ]` for `docker` and `containerd`, as today.
- **Docker:** `virtualisation.docker` with `daemon.settings` for log rotation (`local` driver, size limits) and `live-restore`.
- **Networks:** a oneshot unit creates the external `ingress` network after Docker starts (replaces the Ansible task).
- **Permissions:** `systemd.tmpfiles.rules` create `/srv/appdata/<app>` owned `1000:1000`. This replaces every `init-permissions` container.
- **GPU:** pin `video`/`render` GIDs in Nix; Jellyfin maps `/dev/dri` (not `card1`) and uses those numeric GIDs.
- **Guest agent:** `services.qemuGuest.enable`.
- **Auto-upgrades:** none. Updates come from `flake.lock` bumps (Renovate or `nix flake update`) and an explicit deploy.

## Komodo

- `nixos/modules/komodo.nix` defines `komodo.service`, which runs `docker compose up -d` on `containers/komodo/compose.yaml` from the flake, with `--project-directory /srv/appdata/komodo`, after Docker and the mounts.
- Compose changes: absolute bind paths under `/srv/appdata/komodo`, no `init-permissions`, secrets via `env_file: /run/secrets/komodo.env`, pinned Core/Periphery and MongoDB tags.
- Periphery: `PERIPHERY_ROOT_DIRECTORY=/srv/komodo`, same-path binds for `/srv` and `/run/secrets` (read-only), Docker socket.
- Komodo keeps one Repo (this public repo, no credentials needed) and one Stack per app.
- Redeploys after a merge: Komodo polling or a scheduled Procedure (GitHub webhooks cannot reach the LAN unless exposed through Pangolin; decide later).

## App Compose changes

For CWA, Jellyfin, qBittorrent and Newt:

- Absolute bind paths under `/srv/appdata/<app>`; media paths unchanged.
- Remove the `init-permissions` services.
- Pin image tags (optionally with digests); add `renovate.json` with the Docker Compose manager.
- Secrets: `env_file: [{ path: /run/secrets/<app>.env, required: true }]` instead of Ansible-generated `.env` files.
- Keep service names, ports, the `ingress` network and media mounts unchanged.

## Backups

- **No PBS** (user decision 2026-11-27). VM 200 is rebuilt from the flake and restored from restic; HAOS from its own backups.
- **restic:** `services.restic.backups.appdata` backs up `/srv/appdata` (excluding Jellyfin cache/Trickplay and CWA ingest) to a new TrueNAS dataset `data/backups/containers` (OpenTofu, `prevent_destroy`). The restic password lives in sops.
- **Komodo DB:** Komodo's scheduled database backup writes to `/srv/appdata/komodo/backups`; restic picks it up. Test a restore.
- Retire `ansible/containers-backup.yml` and the rsync mirrors once restic restores have been tested.

## Phases

### Phase 0: Prepare for a public repository
- [x] Run a content secret scan over the full history (`gitleaks git`); fix findings before publishing. (2026-11-27: gitleaks 8.30.1, 11 commits and working tree, no findings; no state, tfvars, vault ciphertext or keys ever committed.)
- [x] Review docs for details you don't want public (2026-11-27). Removed the PVE NIC MAC (never committed). LAN addresses and VM MACs moved to `homelab-secrets/network.json`; docs use placeholders, OpenTofu reads the file (`tofu validate` passes, values unchanged; a user-run plan is still to confirm no changes). Kept: timezone, hardware models, GitHub username, LICENSE name, commit author names and emails (no author rewrite, user decision 2026-11-27). `ansible/vars/nas.yml` still has the NAS address; it is deleted in Phase 5.
- [x] Create the private `homelab-secrets` repo (2026-11-27, `~/Projects/homelab-secrets`, README and .gitignore only); generate the admin age key (2026-11-27, public key `age1eh8qz6d3vt8tvhc7x2mns73rqg5qsmnqzdr8sgwtrayyqx3nfy0qen6jpk`).
- [x] Back up `~/.config/sops/age/keys.txt` in Bitwarden (user, 2026-11-27).
- [x] Add `sops`, `age`, `ssh-to-age`, `nixos-anywhere` (plus `gitleaks`) to `devenv.nix` (2026-11-27).

### Phase 1: Write the NixOS configuration (repo only, no live change)
- [x] Add `flake.nix` with `nixosConfigurations.containers`, plus the disko/sops-nix/secrets inputs (2026-11-27, `nixos-26.05`).
- [x] Write the host modules described above (2026-11-27). See [Phase 1 implementation notes](#phase-1-implementation-notes) for deviations.
- [x] Pre-generate the SSH host key, derive the host age key, write `.sops.yaml` (2026-11-27). Host age key `age1sk602t7psc6ttz3pmlczuf6u9wfzmkzudws4wk2u5kymtzv0rs7qa4hwq7`; key pair encrypted to the admin key only in `homelab-secrets/bootstrap.yaml` (decrypt round-trip checked).
- [x] Migrate the Ansible Vault secrets (minus TREK) into `homelab-secrets/containers.yaml` (user, needs the Vault password): `devenv shell -- bash ansible/migrate-vault-to-sops.sh`. Dry-run with the placeholder example passed. Then commit and push `homelab-secrets`, and run `nix flake update secrets` here.
- [x] Update the Komodo and app Compose files (paths, pins, env files, no init containers) (2026-11-27).
- [x] Add `renovate.json` (2026-11-27).
- [x] Validate (2026-11-27, real `homelab-secrets` at `5071f10`): `nix flake check`, statix/deadnix/nixfmt, `nixos-rebuild build --flake .#containers` (closure 2.6 GiB; generated units checked: Docker drop-in has `RequiresMountsFor=/srv` + the three media mounts and `SupplementaryGroups=homelab`; daemon.json has `live-restore` and the `local` log driver), `docker compose config --quiet` per file (env files stubbed). Not tested: boot under OVMF, mounts, Komodo startup.
- [x] Optional: boot the config in a local VM (`nixos-rebuild build-vm`) to test the mount guard and Komodo startup. Skipped: both were tested on the real VM in Phase 3.

The old Proxmox host is broken and shut down (user-reported 2026-11-27), so the Debian VM and its Komodo are offline: nothing deploys from `master` until the NixOS VM's Komodo is set up in Phase 3. Pushing these Compose changes to `master` is safe.

#### Phase 1 implementation notes

Where the code differs from, or adds to, the design above:

- **Env files:** sops-nix renders the templates to `/run/secrets/rendered/`, a symlink chain (`/run/secrets` → `/run/secrets.d/<generation>`) that containers cannot follow. The `composeEnv` activation step, run right after sops-nix's `setupSecrets`, copies them as plain `0400` root files into `/run/compose-env/` (`<app>.env`, plus `komodo-core.config.toml` holding Core's GitHub account). Core and Periphery bind only that directory, read-only, at the same path. Corrected 2026-11-28: the first version used symlinks from `/run/compose-env` instead, which dangled inside the containers. `containers.yaml` keeps the Vault layout, `<app>: {ENV_VAR: value}`; the variable list per app is in `nixos/modules/secrets.nix`. MongoDB's root password is the same secret as `KOMODO_DATABASE_PASSWORD`.
- **Komodo keys** are not in sops: Core and Periphery generate their key pairs into `/srv/appdata/komodo/keys` on first start, like today. They are app state (restic, restore from the mirror).
- **Periphery** binds `/srv/komodo` only (not all of `/srv`): app Compose files use absolute bind paths, which the host daemon resolves, so Periphery does not need to see `/srv/appdata`. `PERIPHERY_REPO_DIR` is dropped (default `/srv/komodo/repos`).
- **App directories** come from the `appdata-dirs` oneshot (`RequiresMountsFor=/srv`, required by Docker), not `systemd.tmpfiles`: tmpfiles also runs during activation and would create them on the root disk if `/srv` were missing. `/srv` is `nofail`, so the host still boots and SSH works without the data disk; Docker and Komodo stay down.
- **`/mnt/data/containers`** stays mounted, but not required, as the Phase 3 restore source. Remove it in Phase 5.
- **Backups:** `nixos/modules/backups.nix`, enabled in Phase 4 (2026-11-28). The live MongoDB files are excluded; Komodo's dumps are backed up instead.
- **Users:** admin `lc` (UID 1001, wheel, no password), `homelab` 1000:1000, root with the same SSH key. `mutableUsers = false` and no passwords also means no console login: recovery goes through SSH or a rescue ISO.
- **Boot:** systemd-boot, UEFI only (user choice 2026-11-27, no GRUB). GPT with a 1 GiB ESP; `canTouchEfiVariables = false`, booting via the fallback `EFI/BOOT/BOOTX64.EFI`. Requires OVMF on VM 200 (Phase 2). disko targets `/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0`, so it never picks the data disk.
- **GPU:** Jellyfin maps `/dev/dri`; GIDs `render` 303 and `video` 26 (the NixOS static IDs, pinned in `hardware.nix`).
- **Renovate** handles the Compose image tags only (Komodo Core/Periphery grouped; MongoDB majors need dashboard approval). `flake.lock` updates stay manual (`nix flake update`): Renovate cannot fetch the private `secrets` input.
- **No `bootstrap/` folder (2026-11-28):** Komodo's Compose file moved to `containers/komodo/` and Dockge's reference to `containers/dockge/`. NixOS starts Komodo from the flake, so a separate bootstrap tree is no longer needed. Do not create Komodo Stacks for `komodo` or `dockge`. The Ansible bootstrap playbook still reads `bootstrap/` and is retired with the rest of `ansible/` in Phase 5.
- **Pin correction (2026-11-28):** Jellyfin `10.11.11` and qBittorrent `5.1.4` were downgrades: the old VM ran Jellyfin 12.4.0 (the 12.x series follows 10.11) and qBittorrent 5.3.0. Repinned to the newest releases that day: Jellyfin `12.4.20261026-211555`, qBittorrent `5.3.1_v2.1.3-ls490`; CWA, Newt, MongoDB and Komodo were already current. Renovate's version rules now match both tag formats.
- **Image pins (2026-11-27):** Komodo 2.3.4, MongoDB 9.0.8 (what `mongo:latest` was; the database was initialized with `latest` on 2026-11-14, so confirm the live version before restoring), CWA v4.0.8, Jellyfin 10.11.11, qBittorrent 5.1.4-r3-ls453, Newt 1.20.1. None of these are verified against what runs today.

Install (Phase 3) with the pre-generated host key:

```sh
d=$(mktemp -d); install -d -m 755 "$d/etc/ssh"
(cd ../homelab-secrets && sops decrypt --extract '["ssh_host_ed25519_key"]' bootstrap.yaml) > "$d/etc/ssh/ssh_host_ed25519_key"
(cd ../homelab-secrets && sops decrypt --extract '["ssh_host_ed25519_key_pub"]' bootstrap.yaml) > "$d/etc/ssh/ssh_host_ed25519_key.pub"
chmod 600 "$d/etc/ssh/ssh_host_ed25519_key"
nixos-anywhere --flake .#containers --extra-files "$d" debian@<containers-address>
shred -u "$d/etc/ssh/ssh_host_ed25519_key"; rm -rf "$d"
```

### Phase 2: OpenTofu changes (plan reviewed, not applied)
- [x] Add the `scsi1` data disk and the SCSI controller change to `containers_vm.tf` (2026-11-27): 50 GiB thin on `local-lvm` (now a sparse zvol on `local-zfs`: the reinstalled host uses ZFS), `discard`/`ssd`/`iothread` on both disks, `virtio-scsi-single`.
- [x] Switch VM 200 to UEFI for systemd-boot (2026-11-27): `bios = "ovmf"`, `machine = "q35"` (the old VM used the default `pc`), raw 4m `efi_disk` without pre-enrolled keys (Secure Boot off), `pcie = true` on the iGPU. Tags `containers`, `nixos`.
- [x] Add the `data/backups/containers` dataset + NFS share in `truenas/tofu/containers_backup.tf` (2026-11-27): `1000:1000` mode `770`, export restricted to `containers_address`, all clients mapped to `homelab` (restic runs as root on the VM).
- [x] TrueNAS plan reviewed and applied (user, 2026-11-27): 3 added, 0 changed, 0 destroyed; NFS share ID 11, import blocks added for recovery.
- [x] Proxmox plan: reviewed after the host reinstall (2026-11-28): 3 to add (cloud image, snippet, VM 200), nothing else. See [Phase 2 notes](#phase-2-notes).

#### Phase 2 notes

- **Import blocks removed** from `containers_vm.tf` (VM 200, cloud image, snippet): the file now targets the reinstalled host with fresh state, where none of them exist, and an import of a missing object fails the plan. `storage.tf` keeps its `local` import (that storage exists on a fresh install); its rewrite belongs to the [Proxmox reinstall plan](proxmox-reinstall-plan.md) Phase 1.
- **Proxmox plan:** cannot run now (old host down, old state). After the reinstall, with fresh state, expect only creates: VM 200, the cloud image, the snippet. VM 200 is created, not replaced. Stop if anything else changes.
- **TrueNAS:** applied 2026-11-27 (3 added). A fresh plan should now show no changes. The endpoint is an IP and the NAS certificate has no IP SAN, so local runs need `TF_VAR_truenas_insecure=true` (or a certificate that covers the endpoint). `homelab.backups.enable` stays off until Phase 4.
- **To check in Phase 3:** the Debian cloud image boots under OVMF (it ships an ESP for UEFI); Jellyfin hardware transcoding with the iGPU on a q35 PCIe port and `rombar` (the guest PCI path and `/dev/dri` names will differ from the old `00:10.0`/`card1`; the Compose file maps all of `/dev/dri`).
- **Install user:** cloud-init creates the `debian` user with sudo and the GitHub SSH keys, not root. Run `nixos-anywhere` against `debian@<containers-address>`; it uses sudo for the kexec.

### Phase 3: Migrate (requires authorization; downtime)
- [x] Final config mirror to `/mnt/data/containers` (2026-11-27, done before the Proxmox reinstall).
- [x] On the reinstalled host: apply VM 200 from the reviewed OpenTofu plan (2026-11-28: 3 added; the first start hung on the host's crashed `i915`, fixed by binding the iGPU to `vfio-pci` in `proxmox/install/first-boot.sh` and rebooting; VM untainted, plan clean). Added `prevent_destroy` and `ignore_changes` for the bootstrap inputs.
- [x] Format and label the data disk (`mkfs.ext4 -L appdata`, from the Debian bootstrap; 2026-11-28). The Debian cloud image booted under OVMF; the iGPU appears in the guest at `01:00.0` with `i915`.
- [x] Install with `nixos-anywhere --flake .#containers --extra-files <host key>` (user-run, 2026-11-28). Host key matches `bootstrap.yaml`; no failed units; `/srv` mounted from `sdb` by label.
- [x] Restore the app configs into `/srv/appdata/<app>`; check ownership `1000:1000` (2026-11-28, [commands](#restoring-app-configs)). CWA, Jellyfin and qBittorrent configs copied from `/mnt/data/containers`; a checksum rsync dry run then showed no differences, and every file is `1000:1000`. Not yet checked: whether the apps start with them. Komodo keys and old dumps were not copied (see below).
- [x] Start Komodo, create the Stacks from the Resource Sync, deploy the apps (2026-11-28). All four run on the current pins with no errors in their logs: Jellyfin 12.4.0 (no database migrations needed), qBittorrent 5.3.1, CWA v4.0.8 (healthy), Newt 1.20.1 (connected to Pangolin 1.26.0). Jellyfin and qBittorrent first started on the wrong, older pins for a few minutes; both were stopped and their configs restored again from `/mnt/data/containers` (checksum match) before redeploying.
  The Stacks are declared in [`containers/komodo/resources.toml`](../containers/komodo/resources.toml); the sync itself exists only in the UI (name `homelab-gitops`, repo `LCernei/homelab-gitops`, account `LCernei`, branch `master`, resource path `containers/komodo/resources.toml`). Each Stack clones the repo into `/srv/komodo/stacks/<name>`. Core clones the private repo with a read-only GitHub token from `homelab-secrets` (`komodo/GITHUB_TOKEN`). `km` (inside `komodo-core`) needs a Komodo API key to deploy; none exists yet.
- [x] Verify each app in its UI (user-reported 2026-11-28: all apps look fine). VA-API works inside the Jellyfin container (iHD driver, `renderD128`).
- [x] Newt/Pangolin routes work from outside the LAN (user-reported 2026-11-28).
- [x] Confirm a real Jellyfin hardware transcode (2026-11-28): the ffmpeg log shows VA-API decode and scaling on `renderD128` (iHD) and `h264_qsv` encode, at about 8× real time; playback with a live quality change looked fine (user-reported).
- [x] Test the mount guard: with one NFS export unavailable, Docker must not start (2026-11-28, user-run). `docker.service` lists `/srv` and the movies, books and documents mounts in `RequiresMountsFor`. With Docker, its socket and `komodo` stopped and the documents mount pointed at a nonexistent export (runtime drop-in), `systemctl start docker` failed with a dependency error, socket activation (`docker ps`) did not start the daemon, and `/mnt/data/media/documents` stayed an empty, unmounted directory. After removing the drop-in, everything started again, and `live-restore` reattached the running containers without restarting them. [Procedure](#testing-the-mount-guard).

#### Testing the mount guard

As root on the VM. The app containers keep running throughout (`live-restore`; `komodo.service` has no `ExecStop`); only the Docker API is down. The drop-in lives in `/run`, so a reboot also removes it.

```sh
systemctl stop komodo docker.socket docker
systemctl stop mnt-data-media-documents.automount mnt-data-media-documents.mount
mkdir -p /run/systemd/system/mnt-data-media-documents.mount.d
printf '[Mount]\nWhat=<nas-address>:/mnt/data/media/nonexistent\n' \
  > /run/systemd/system/mnt-data-media-documents.mount.d/test-broken.conf
systemctl daemon-reload
systemctl start docker; echo "exit=$?"      # expect a dependency failure, exit 1
systemctl start docker.socket; timeout 20 docker ps; systemctl is-active docker   # stays inactive
ls -A /mnt/data/media/documents             # empty, not mounted
# Restore. Repeated socket-activation attempts trip the mount unit's start limit,
# so reset it before starting again.
rm -r /run/systemd/system/mnt-data-media-documents.mount.d
systemctl daemon-reload
systemctl reset-failed mnt-data-media-documents.mount docker.socket docker
systemctl start mnt-data-media-documents.automount docker.socket docker komodo
docker ps --format '{{.Names}}\t{{.Status}}'   # uptimes unchanged, except komodo-periphery
journalctl -u komodo-periphery-reconnect -b   # "restarting komodo-periphery"
```

Scope: the guard keeps `dockerd` from starting without its mounts, which covers a boot with the NAS down. If a mount drops while the daemon runs, systemd stops `dockerd`, but with `live-restore` the containers keep running; their bind mounts point at the hung NFS mount, not at the local directory, so they cannot write to the root disk.

Side effect found on 2026-11-28: Periphery bind-mounts the socket *file* `/var/run/docker.sock`. systemd owns that socket (`docker.socket`) and passes it to `dockerd`, so restarting `docker.service` alone keeps the file. Stopping `docker.socket`, as this test does, creates a new socket on the next start, while Periphery (kept running by `live-restore`) still holds the old inode and logs `Cannot connect to the Docker daemon`. It was broken from the mount guard test until the Phase 4 restore test. Fix (deployed and tested 2026-11-28): `komodo-periphery-reconnect.service` (`nixos/modules/komodo.nix`) is wanted by and part of `docker.socket`. Each time the socket starts, it compares the host socket's inode with the one inside Periphery and runs `docker restart komodo-periphery` only when they differ; app containers are not touched. Test: after `systemctl restart docker.socket`, the unit logged `Periphery socket inode '8938' differs from host '16747'` and restarted only Periphery; the apps kept their uptimes and Periphery logged no connection errors.

#### Restoring app configs

Run on the VM as `lc`, before any app Stack exists in Komodo, so no app is writing to its config. The copy runs as `homelab` (UID 1000): the NFS export squashes root, and files land owned `1000:1000` in the directories `appdata-dirs` already created. The host has no `rsync` package, so take it from nixpkgs. Do a dry run first.

```sh
R=$(nix build --no-link --print-out-paths nixpkgs#rsync)/bin/rsync
src=/mnt/data/containers dst=/srv/appdata
for app in cwa jellyfin qbittorrent; do
  sudo -u homelab "$R" -a --numeric-ids --dry-run --itemize-changes \
    --exclude=/data/trickplay/ "$src/$app/config/" "$dst/$app/config/" | tail -n 3
done
# Then repeat without --dry-run, and check:
sudo find /srv/appdata/{cwa,jellyfin,qbittorrent} \( ! -user 1000 -o ! -group 1000 \) | head
```

- `--exclude=/data/trickplay/` only applies to Jellyfin (regenerable previews; the mirror already excluded them).
- **Komodo:** skip `keys/`. Core and Periphery generate a matching pair on first start, and MongoDB was fresh on 2026-11-14, so the old keys protect nothing. The old database dumps (14 dated folders, latest `2026-11-27_01-41-52`) stay on the NAS in `/mnt/data/containers/komodo/backups/`. They are not copied into `/srv/appdata/komodo/backups/`, where Komodo's backup rotation could delete them. Use them only if you want the old Stack definitions back (they point at the Debian paths).
- **Skipped:** `dockge/data` (Dockge dropped) and `trek/state` (TREK dropped). CWA ingest was never mirrored.

### Phase 4: Backups
- [x] Enable restic; run, then test a restore of one app's config (2026-11-28). Password `restic/RESTIC_PASSWORD` added to `homelab-secrets` (`11f736c`); `homelab.backups.enable = true`. The first manual run initialized the repository on the NAS share (`nfs4`, files `1000:1000`) and saved snapshot `fede66e4`: 286 files, 43 MiB (33 MiB stored) in 4 s; the timer runs daily at 03:30. A restore of qBittorrent's config into `/root/restore-test` gave 16 files, `1000:1000`, identical to the live copy except the live `ipc-socket`. [Commands](#restic-commands).
- [x] Verify Komodo DB dumps and a test restore (2026-11-28). Komodo's scheduled backup wrote `2026-11-28_01-00-00` (one `.gz` per collection). End-to-end test: a fresh dump (`km database backup`), backed up by restic, deleted, restored from restic (checksums match), then restored into the live MongoDB with Core stopped. All collections came back with the same document counts (4 Stacks `cwa,jellyfin,newt,qbittorrent`, Sync `homelab-gitops`, 3 Procedures, 1 Server, 1 User); only `Stats` grew, from Core's per-minute writes. Core came back (HTTP 200), Periphery reconnected, apps untouched. [Commands](#komodo-database-restore).

#### restic commands

As root on the VM. `restic-appdata` is the NixOS wrapper with the repository and password set.

```sh
systemctl start restic-backups-appdata      # manual run (same as the timer)
journalctl -u restic-backups-appdata -n 40 --no-pager
restic-appdata snapshots
restic-appdata restore latest --include /srv/appdata/<app> --target /root/restore-test
diff -r /root/restore-test/srv/appdata/<app> /srv/appdata/<app>
```

For a real restore, stop the app's Stack in Komodo first and restore with `--target /`.

#### Komodo database restore

As root on the VM. `km database restore` writes to a separate *target* database (default `localhost`), so pass the target settings; the password comes from the env file inside the container. Pick the dump folder from `/srv/appdata/komodo/backups` (restore it from restic first if needed).

```sh
CF=$(systemctl show -p ExecStart komodo | grep -o -e "--file [^ ]*" | cut -d" " -f2)
docker stop komodo-core
docker compose --project-name komodo --file "$CF" --project-directory /srv/appdata/komodo run --rm --no-deps \
  -e KOMODO_CLI_DATABASE_TARGET_ADDRESS=mongo:27017 -e KOMODO_CLI_DATABASE_TARGET_USERNAME=komodo \
  -e KOMODO_CLI_DATABASE_TARGET_DB_NAME=komodo --entrypoint sh core \
  -c 'KOMODO_CLI_DATABASE_TARGET_PASSWORD="$KOMODO_DATABASE_PASSWORD" exec km database restore -y -r <dump-folder>'
docker start komodo-core
```

Note: while this was done (2026-11-28), git over SSH to GitHub hung (`git ls-remote` timed out, plain `ssh -T` worked). The deploy then used the local secrets checkout at the locked commit: `--override-input secrets path:<path>/homelab-secrets`.

### Phase 5: Clean up and publish
- [x] Delete `ansible/`, the Ansible Vault example, `ansible/templates`, `containers/dockge/`, `containers/trek/` and their references outside the docs rewritten below (2026-11-28). Ansible is dropped from `devenv.nix`; `.env.example` comments point at `homelab-secrets`. The local Vault ciphertext was deleted too (user request, 2026-11-28); a copy with its password stays in Bitwarden.
- [x] Keep the Debian cloud-init snippet and image resources (2026-11-28): they are still the nixos-anywhere install bootstrap for VM 200 (`proxmox/tofu/containers_vm.tf`), needed again in Stage 8 Phase 3.
- [x] Remove the `/mnt/data/containers` mount (Phase 3 restore source) from `nixos/modules/nas-mounts.nix`; deploy (2026-11-28, user-run; `findmnt` empty, no failed units).
- [x] Rewrite `docs/inventory.md`, `docs/recovery.md`, `docs/backups.md` and `docs/komodo-layout.md` for the new layout; drop obsolete status notes (2026-11-28). The README and link anchors were updated with them. Not rewritten: `truenas/README.md`, `truenas/tofu/README.md` and `docs/hardware.md` still describe the Debian host in places.
- [x] Rewrite Git history before publishing (2026-11-28, local only): `git filter-repo --replace-text` and `--replace-message` replaced every `network.json` value in all 34 commits with its placeholder (`<lan-cidr>`, `<gateway>`, `<pve-address>`, `<nas-address>`, `<haos-address>`, `<containers-address>`, `<haos-mac>`, `<containers-mac>`), plus one old Proxmox VM MAC (`<vm-mac>`). A scan of the rewritten history finds no `network.json` value, LAN address or MAC; the final tree is unchanged. `gitleaks git`: 34 commits, no leaks.
- [x] Retire `data/containers` (user decision 2026-11-28): deleted through OpenTofu with its snapshots, permissions, NFS share 9 and snapshot task 2 (two applies: `force_destroy` first, then 4 destroyed; plan clean afterwards). It held the old Debian config mirror and the old Komodo dumps; the live app data is in restic.
- [x] Force-push the rewritten `master` and make the repository public (2026-11-28). Re-point everything that tracked the old history (2026-11-28): the four Stack clones in `/srv/komodo/stacks/` were clean on old commits and were reset to the rewritten `master` (`git fetch` + `reset --hard`); the app Compose files were identical, so no redeploy and no container restarts. Core's Resource Sync cache (`/repo-cache` in `komodo-core`) was already on the new `master`. The laptop checkout is the only other clone. Pre-rewrite commits can still be fetched from GitHub by SHA; accepted (user decision 2026-11-28: private LAN addresses and VM MACs only).

## Open questions

- Resolved 2026-11-28: Komodo picks up merges with the scheduled Procedure `auto-sync` (every 15 minutes, [Komodo layout](komodo-layout.md#auto-sync)); no webhook.
- Should the data disk survive a `tofu destroy` of VM 200 (for example, a disk owned separately and attached by path), or are restic restores enough?
- Resolved 2026-11-28: `data/containers` is retired (see Phase 5).
