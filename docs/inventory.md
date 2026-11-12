# Homelab inventory

This is a compact orientation guide for people and automation working in this repository. It describes the last inspected layout; confirm live state before relying on it for a change.

## Hosts

| System | Address/name | Role | State and recovery notes |
|---|---|---|---|
| Proxmox VE | `<pve-address>`, node `gmktecpve` | Hypervisor for HAOS and guests | PVE 9.2.3. Debian template 9000 remains destroyed. HAOS VM 201 remains. VM 200 was recreated on 2026-11-11 (user-reported OpenTofu apply). Local state is private; the chosen state-loss recovery method is re-import from surviving live resources. |
| Debian VM | VM 200; live name is the legacy value; target PVE name and guest hostname at next recreation: `containers` | Container services host | The current guest was created from Debian Trixie's `genericcloud` image. OpenTofu/Cloud-Init now define the next build with Debian's `generic` image and PVE/guest name `containers`. The user plans to recreate the VM; these repository edits have not renamed the live guest. Guest `free -h` reported 5.5 GiB available from 5.8 GiB and no swap. Ansible completed successfully (user-reported). Docker Engine was active, Compose v5.7.0, all required NFSv4.2 mounts verified, and app-data permissions `1000:1000`/`770`. Intel iGPU PCI device `8086:46d4` is visible in the guest. The standard Debian kernel `6.12.116+deb13-amd64` was running; PCI path `00:10.0` maps to `/dev/dri/card1` and `/dev/dri/renderD128` (user-reported). Confirm hardware access after restoring Jellyfin. |
| Home Assistant OS VM | VM 201 on PVE | Home automation | Restore through HAOS backup procedures after recreating VM hardware. The HAOS VM definition and USB passthrough are PVE-level concerns. |
| TrueNAS SCALE | `truenas.local` | NFS media storage and manual config backup target | SCALE 25.10.4, pool `data`. Existing media datasets and NFS exports are inventoried under `truenas/`; manual container config mirrors completed successfully (user-reported 2026-11-12); a manual app-config restore also worked (user-reported). Dedicated backup datasets, schedules, and HAOS/Komodo restore tests remain pending. |

Technitium DNS, a local reverse proxy, TrueCommand, and an identity provider are planned; none is recorded as deployed. See the [roadmap](roadmap.md) for how they fit together and for the DNS bootstrap dependency to avoid.

Observed physical host hardware is recorded in the [hardware inventory](hardware.md). The TrueNAS DIMM part is now recorded; only the PCB-specific board revision remains unknown because firmware reports generic DMI strings.

## Services and storage

| Service | Compose file | Persistent data / host path | NAS dependency |
|---|---|---|---|
| Jellyfin | `containers/jellyfin/compose.yaml` | Config and Trickplay: `./config` (Trickplay under `./config/data/trickplay`); cache: `./cache` beside the Compose file | Reads movies from `/mnt/data/media/movies` |
| Calibre-Web Automated (CWA) | `containers/cwa/compose.yaml` | Config: `./config` beside the Compose file; ingest: `./ingest` (intentionally excluded from backups) | Uses `/mnt/data/media/books` as the library |
| qBittorrent | `containers/qbittorrent/compose.yaml` | Config: `./config` beside the Compose file | Reads and writes under `/mnt/data/media` |
| Newt | `containers/newt/compose.yaml` | Ansible Vault delivery is implemented; Ansible writes an ignored `.env` on the VM. Vault and its password are backed up in Bitwarden (user-reported); Newt secret delivery has not been separately confirmed. | Shares the `ingress` bridge with CWA and Jellyfin; Ansible ensures the network exists |
| Dockge | `containers/dockge/compose.yaml` | App data: `/mnt/data/containers/dockge/data`; stacks directory: `/mnt/data/containers` | Reference definition retained for now; no live change made |
| Komodo | `containers/komodo/compose.yaml` | MongoDB data/config and Core/Periphery keys use local directories beside the Compose file; Core database backups go to `/mnt/data/containers/komodo/backups`; Periphery root is `/home/debian/komodo` | Reference definition only; not deployed. Core UI listens on port 9120. Periphery has Docker socket access. Add database and initial admin passwords to Ansible Vault. Configure private GitHub access later with a read-only token in Komodo's Git account settings. |

The tracked Compose definitions target local config directories beside the CWA, Jellyfin, qBittorrent, and Komodo Compose files; the user reported a successful local-to-NAS config mirror on 2026-11-12. Migration completeness and app functionality were not separately confirmed; the NAS config folders now reflect the local source and must not be treated as independent pre-migration copies. Jellyfin cache is in `./cache`; Trickplay is inside `./config/data/trickplay`. Both are regenerable and excluded from backups by default. These runtime directories are ignored by Git. `/mnt/data/containers` remains in use for the config mirrors, Dockge data, and Komodo database backups. CWA ingest is local in the tracked Compose definition. The container-data export is mounted over NFSv4.2 with UID/GID 1000 and mode 770. The user moved the service data directories there earlier; a read-only comparison showed them only in the destination at that time. The old dataset and share were removed through the user-reported TrueNAS OpenTofu apply; a read-only check confirmed the old dataset no longer exists. The tracked files are not deployed automatically. Dockge's Compose reference is retained for now; no live change was made.

## NAS layout

Observed NFS exports:

| Dataset path | Container host mountpoint | Consumers | Current protection status |
|---|---|---|---|
| `data/media/movies` | `/mnt/data/media/movies` | Jellyfin, qBittorrent | Dataset root `1000:1000`, mode `775`, basic POSIX ACL observed 2026-11-12; no snapshots observed |
| `data/media/books` | `/mnt/data/media/books` | CWA, qBittorrent | Dataset root `1000:1000`, mode `775`, basic POSIX ACL observed 2026-11-12; no snapshots observed |
| `data/media/documents` | `/mnt/data/media/documents` | Available to container host | Dataset root `1000:1000`, mode `775`, basic POSIX ACL observed 2026-11-12; no snapshots observed |
| `data/containers` | `/mnt/data/containers` | Container app data | Mounted over NFSv4.2; UID/GID 1000 and mode 770 verified. Read/write export has no host allowlist. Manual config mirror succeeded (user-reported 2026-11-12); a manual app-config restore also worked (user-reported; app unspecified). Current status of every app was not separately verified. |

The parent `data/media` dataset root also has UID/GID 1000 and mode 775 with only the basic POSIX ACL entries, observed over read-only SSH on 2026-11-12. The NFS share allow-lists were empty when inspected. The planned `data/backups/homeassistant`, `data/backups/containers`, and optional `data/backups/proxmox` datasets do not yet exist. See [backup plan](backups.md) and [TrueNAS notes](../truenas/README.md).

## What is authoritative today?

- **Live state:** PVE, HAOS, TrueNAS, and Debian VM 200 at DHCP address `<containers-address>` (user-reported OpenTofu output). The next recreation is intended to use the PVE name and hostname `containers`. Experimental template 9000 remains absent.
- **Compose:** the tracked files under `containers/` preserve selected configurations for recovery. Docker Engine, Ansible host configuration, and the NFS mounts are active on Debian (user-reported); the tracked definitions remain recovery/reference copies, and Git is not yet the deployment mechanism. Dockge's reference definition is retained for now; no live change was made.
- **TrueNAS:** `truenas/inventory.yaml` records observed storage plus explicitly labeled plans. The container data dataset and read/write NFS share are configured; UID/GID 1000 and mode 770 are verified. The NFS share has no host/network allowlist, so any client that can reach TrueNAS can request it. The user reports removing the former empty dataset and share with OpenTofu; a read-only check confirmed the dataset is absent. TrueNAS state is ignored by Git; the chosen recovery method is [re-import from live resources](opentofu-state-recovery.md), not external state backups.
- **PVE:** `docs/recovery.md` records observed host and HAOS settings. Debian VM 200 is live; its next recreation is defined in Git with the name `containers`. Template 9000 remains destroyed and HAOS VM 201 remains managed. The state is ignored by Git; [re-import from live resources](opentofu-state-recovery.md) is the chosen recovery method. The full recovery workflow remains untested.
- **Backups:** manual rsync config mirrors to `data/containers` completed successfully (user-reported 2026-11-12). A manual app-config restore also worked (user-reported), and Vault/password are backed up in Bitwarden. Dedicated backup datasets, scheduled backups, snapshots, and HAOS/Komodo restore tests remain outstanding; see [backup status and plan](backups.md).
- **Secrets and state:** live outside Git. See `AGENTS.md` for repository handling rules.
