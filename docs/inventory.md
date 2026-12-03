# Homelab inventory

A compact orientation guide for people and automation working in this repository. It describes the layout last inspected (2026-11-28); confirm live state before relying on it for a change.

LAN addresses and VM MACs are written as placeholders (`<pve-address>`, `<nas-address>`, `<haos-address>`, `<containers-address>`, `<gateway>`, `<lan-cidr>`). Their values live in `network.json` in the private `homelab-secrets` repository, which OpenTofu (`proxmox/tofu/network.tf`, `truenas/tofu/network.tf`) and the NixOS flake (`secrets` input) read.

## Hosts

| System | Address/name | Role | Defined by | State |
|---|---|---|---|---|
| Proxmox VE | `<pve-address>`, node `pve` | Hypervisor for VMs 200 and 201 | Unattended install (`proxmox/install/`) + OpenTofu (`proxmox/tofu/`) | Reinstalled 2026-11-27: PVE 9.3, ZFS root, systemd-boot, `vmbr0` on `enp3s0`. Host layer, PCI mapping `iGPU` and USB mapping `haos-radio` applied from OpenTofu; a fresh plan was clean. |
| Containers VM | VM 200 `containers`, `<containers-address>` | Docker host for the apps and Komodo | OpenTofu (VM hardware) + NixOS flake `.#containers` (`nixos/`) | NixOS 26.05, installed with nixos-anywhere 2026-11-28. 4 vCPU, 6 GiB, OVMF/q35, 40 GiB OS disk (`scsi0`, disko) and 50 GiB data disk (`scsi1`, ext4 label `appdata`, mounted at `/srv`). iGPU passed through; Jellyfin hardware transcoding verified. |
| Home Assistant OS | VM 201 `haos`, `<haos-address>` | Home automation | OpenTofu (`proxmox/tofu/haos_vm.tf`) | 2 vCPU, 2 GiB, 32 GiB disk, OVMF/q35, USB mapping `haos-radio` (`1a86:55d4`). Recreated 2026-11-27 and restored from its TrueNAS backup (user-reported). |
| TrueNAS SCALE | `truenas.local`, `<nas-address>` | NFS media, backup targets | OpenTofu (`truenas/tofu/`), import-first | 25.10.8 (export of 2026-11-13). Pool `data`, a two-disk ZFS mirror. See [TrueNAS notes](../truenas/README.md) and [coverage](truenas-tofu-coverage.md). |
| Pangolin | Separate public host (address omitted) | Remote access entrypoint; Newt on VM 200 connects to it | Not tracked here | See [Pangolin notes](pangolin.md). Routes from outside the LAN work (user-reported 2026-11-28). |

Physical hardware is in the [hardware inventory](hardware.md). Technitium DNS, a local reverse proxy, TrueCommand and an identity provider are planned, not deployed; see the [roadmap](roadmap.md).

## Services on the containers VM

All app Compose files live in `containers/<app>/compose.yaml` and deploy as Komodo Stacks (declared in [`containers/komodo/resources.toml`](../containers/komodo/resources.toml)). Komodo itself is started by NixOS. See the [Komodo layout](komodo-layout.md).

| Service | Image pin | Ports | Persistent data | NAS mounts | Secrets |
|---|---|---|---|---|---|
| Jellyfin | `jellyfin/jellyfin:12.4.20261026-211555` | 8096/tcp, 7359/udp | `/srv/appdata/jellyfin/config`; cache `/srv/appdata/jellyfin/cache` (regenerable) | `/mnt/data/media/movies` (read-only) | None |
| Calibre-Web Automated | `crocodilestick/calibre-web-automated:v4.0.8` | 8083 | `/srv/appdata/cwa/config`; `/srv/appdata/cwa/ingest` (transient) | `/mnt/data/media/books` | `cwa.env` (optional Hardcover token) |
| qBittorrent | `lscr.io/linuxserver/qbittorrent:5.3.1_v2.1.3-ls490` | 8080, 6881/tcp+udp | `/srv/appdata/qbittorrent/config` | `/mnt/data/media` | None |
| BentoPDF | `bentopdfteam/bentopdf-simple:2.8.12` | 3000 (container 8080) | None (client-side processing) | None | None |
| Driving theory | `ghcr.io/jcernei/driving-theory:1.0.0` (private) | None (container 3000, `ingress` only) | `/srv/appdata/driving` (SQLite; daily copy in `backup/`) | None | GHCR pull via Komodo registry account `LCernei` |
| Newt | `fosrl/newt:1.20.1` | None | None | None | `newt.env` |
| Komodo Core, Periphery, MongoDB | `komodo-core`/`komodo-periphery:2.3.4`, `mongo:9.0.8` | 9120 (Core UI) | `/srv/appdata/komodo/{mongo,keys,backups}`; `/srv/komodo` (clones, regenerable) | None | `komodo.env`, `komodo-core.config.toml` |

Jellyfin, CWA, BentoPDF, Driving theory and Newt share the external Docker bridge network `ingress`, created by the `docker-network-ingress` unit. Secrets come from `homelab-secrets/containers.yaml` (sops-nix) and are written as plain root-only files to `/run/compose-env/` on every boot and deploy (`nixos/modules/secrets.nix`). Image tags are pinned; Renovate opens update PRs (`renovate.json`).

## Storage

### Containers VM

```text
/srv/                       data disk (scsi1, label appdata); not managed by disko
├── appdata/<app>/          app state, owned 1000:1000 (homelab), backed up by restic
└── komodo/                 Periphery root: repo clones and stack run dirs (regenerable)
/run/compose-env/           app env files rendered from sops (root, 0400)
/mnt/data/media/{movies,books,documents}   NFSv4.2 automounts, required by Docker
/mnt/backups/containers     NFSv4.2 automount, restic repository
```

Mount guard: `docker.service` has `RequiresMountsFor` on `/srv` and the three media mounts, so Docker stays down when one is missing and containers never write into a bare local directory. Tested 2026-11-28 ([procedure](nixos-containers-plan.md#testing-the-mount-guard)). The restic unit likewise requires `/srv` and its repository mount.

### TrueNAS datasets and exports

| Dataset | Export / consumer | Access | Protection |
|---|---|---|---|
| `data/media/movies` | VM 200 `/mnt/data/media/movies` (Jellyfin, qBittorrent) | `1000:1000` `775`, Mapall `homelab`, no allow-list | None |
| `data/media/books` | VM 200 `/mnt/data/media/books` (CWA, qBittorrent) | Same as movies | Snapshots Sunday 03:15, kept 30 days |
| `data/media/documents` | VM 200 `/mnt/data/media/documents` | Same as movies | None |
| `data/backups/containers` | VM 200 `/mnt/backups/containers` (restic) | `1000:1000` `770`, NFS share ID 11, restricted to `<containers-address>`, all clients mapped to `homelab` | restic retention (see [backups](backups.md)) |
| `data/backups/homeassistant` | HAOS network storage `homeassistant` | `0:0` `770`, NFS share ID 10, root mapped, no allow-list (user choice) | HAOS keeps 3 weekly backups |
| `data/users`, `data/users/lc` | Not exported to the VMs | `0:0` `755`; `3001:3001` `774` | None |

All ten non-internal datasets are unencrypted LZ4 with no quotas. Snapshots on the NAS are not a second copy; nothing is copied off the NAS yet (open decision in `TASKS.md`). The old `data/containers` dataset (Debian config mirror) and its NFS share 9 were deleted on 2026-11-28.

## What is authoritative

- **Proxmox host and VMs:** `proxmox/install/` and `proxmox/tofu/`. State is local and ignored by Git; lost state is recovered by [re-importing live resources](opentofu-state-recovery.md).
- **Containers VM OS:** the NixOS flake. Deployed from the laptop with `nixos-rebuild switch --flake .#containers --target-host root@<containers-address>`; there are no automatic upgrades.
- **Apps:** `containers/<app>/compose.yaml` on `master`, deployed by Komodo from its own clones. Automatic redeploy after a merge is not configured yet (open question).
- **TrueNAS:** `truenas/tofu/` for the datasets, shares, permissions, snapshots, services and alert targets it declares; everything else is live configuration only (see [coverage](truenas-tofu-coverage.md)).
- **HAOS:** its own configuration and backups; only the VM hardware is in OpenTofu.
- **Secrets:** the private `homelab-secrets` repository (sops + age); the admin age key is backed up in Bitwarden. Never in this repository.
- **Backups and recovery:** [backups](backups.md) and [recovery](recovery.md).
