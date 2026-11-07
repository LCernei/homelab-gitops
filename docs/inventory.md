# Homelab inventory

This is a compact orientation guide for people and automation working in this repository. It describes the last inspected layout; confirm live state before relying on it for a change.

## Hosts

| System | Address/name | Role | State and recovery notes |
|---|---|---|---|
| Proxmox VE | `<pve-address>`, node `gmktecpve` | Hypervisor for the Docker and HAOS VMs | PVE 9.2.3. The three existing guests are imported into local OpenTofu state; the follow-up plan reported no changes. VM and host recovery notes are in [recovery](recovery.md). |
| Debian VM | `<containers-address>`, VM 200 | Docker services | Debian 13. Docker service waits for the movies, books, and documents NFS mounts. Compose files in this repo are reference copies; Dockge still manages live stacks from `/home/debian/docker`. |
| Home Assistant OS VM | VM 201 on PVE | Home automation | Restore through HAOS backup procedures after recreating VM hardware. The HAOS VM definition and USB passthrough are PVE-level concerns. |
| TrueNAS SCALE | `truenas.local` | NFS media storage and planned backup target | SCALE 25.10.4, pool `data`. Existing media datasets and NFS exports are inventoried under `truenas/`; backup datasets and backup jobs are planned, not configured. |

Technitium DNS, a local reverse proxy, TrueCommand, and an identity provider are planned; none is recorded as deployed. See the [roadmap](roadmap.md) for how they fit together and for the DNS bootstrap dependency to avoid.

Observed physical host hardware is recorded in the [hardware inventory](hardware.md). The TrueNAS DIMM part is now recorded; only the PCB-specific board revision remains unknown because firmware reports generic DMI strings.

## Services and storage

| Service | Compose file | Persistent data / host path | NAS dependency |
|---|---|---|---|
| Jellyfin | `stacks/jellyfin/compose.yaml` | `/home/debian/docker/jellyfin/config` and `cache` | Reads movies from `/mnt/data/media/movies` |
| Calibre-Web Automated (CWA) | `stacks/cwa/compose.yaml` | `/home/debian/docker/cwa/config` and `ingest` | Uses `/mnt/data/media/books` as the library |
| qBittorrent | `stacks/qbittorrent/compose.yaml` | `/home/debian/docker/qbittorrent/config` | Reads and writes under `/mnt/data/media` |
| Newt | `stacks/newt/compose.yaml` | `PANGOLIN_ENDPOINT`, `NEWT_ID`, and `NEWT_SECRET` supplied in an untracked `.env` or deployment secret store | Joins the CWA and Jellyfin Docker networks |
| Dockge | `stacks/dockge/compose.yaml` | `/home/debian/docker/dockge/data`; currently manages `/home/debian/docker` | No direct media mount |

Current service bind paths and network names are operationally significant. Check the live stack before changing them.

## NAS layout

Observed NFS exports:

| Dataset path | Docker mountpoint | Consumers | Current protection status |
|---|---|---|---|
| `data/media/movies` | `/mnt/data/media/movies` | Jellyfin, qBittorrent | No snapshots observed at inventory time |
| `data/media/books` | `/mnt/data/media/books` | CWA, qBittorrent | No snapshots observed at inventory time |
| `data/media/documents` | `/mnt/data/media/documents` | Available to Docker host | No snapshots observed at inventory time |

The NFS share allow-lists were empty when inspected. The planned `data/backups/homeassistant`, `data/backups/docker-appdata`, and optional `data/backups/proxmox` datasets do not yet exist. See [backup plan](backups.md) and [TrueNAS notes](../truenas/README.md).

## What is authoritative today?

- **Live state:** PVE, Debian, HAOS, and TrueNAS. Inspect before making operational changes.
- **Docker Compose:** the tracked files under `stacks/` preserve selected configurations, but the live stacks are still managed from the Debian VM by Dockge. Git is not yet the deployment mechanism.
- **TrueNAS:** `truenas/inventory.yaml` is an observed inventory. `truenas/tofu/` is import-first configuration for existing datasets and NFS shares; it has not yet been imported into managed state or applied.
- **PVE:** `docs/recovery.md` records observed VM settings. The three existing guests are imported into the local state under `proxmox/tofu/`, and a follow-up plan reported no changes. The state is ignored by Git and needs a secure backup outside the checkout.
- **Backups:** [backup plan](backups.md) is a design. NAS backup targets, scheduled backups, snapshots, and restore tests remain outstanding.
- **Secrets and state:** live outside Git. See `AGENTS.md` for repository handling rules.
