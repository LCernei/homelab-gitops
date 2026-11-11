# Homelab inventory

This is a compact orientation guide for people and automation working in this repository. It describes the last inspected layout; confirm live state before relying on it for a change.

## Hosts

| System | Address/name | Role | State and recovery notes |
|---|---|---|---|
| Proxmox VE | `<pve-address>`, node `gmktecpve` | Hypervisor for HAOS and guests | PVE 9.2.3. Debian template 9000 remains destroyed. HAOS VM 201 remains. Docker VM 200 was recreated on 2026-11-11 (user-reported OpenTofu apply). Local state needs a secure backup. |
| Debian VM | VM 200, running; DHCP `<containers-address>` (OpenTofu output and PVE UI screenshot) | Docker services host | Recreated from Debian Trixie GenericCloud using OpenTofu and Cloud-Init on 2026-11-11 (user-reported apply; PVE UI confirms running). Guest `free -h` reports 5.5 GiB available from 5.8 GiB and no swap. Ansible completed successfully (user-reported). The user verified Docker active, Compose v5.7.0, all four NFSv4.2 mounts, and app-data ownership/mode `1000:1000`/`770`. Intel iGPU PCI device `8086:46d4` is visible in the guest. The standard Debian kernel `6.12.116+deb13-amd64` is now running; PCI path `00:10.0` maps to `/dev/dri/card1` and `/dev/dri/renderD128` (user-reported). The tracked Jellyfin Compose mapping has been corrected to `card1`; confirm hardware access after restoring the container. |
| Home Assistant OS VM | VM 201 on PVE | Home automation | Restore through HAOS backup procedures after recreating VM hardware. The HAOS VM definition and USB passthrough are PVE-level concerns. |
| TrueNAS SCALE | `truenas.local` | NFS media storage and planned backup target | SCALE 25.10.4, pool `data`. Existing media datasets and NFS exports are inventoried under `truenas/`; backup datasets and backup jobs are planned, not configured. |

Technitium DNS, a local reverse proxy, TrueCommand, and an identity provider are planned; none is recorded as deployed. See the [roadmap](roadmap.md) for how they fit together and for the DNS bootstrap dependency to avoid.

Observed physical host hardware is recorded in the [hardware inventory](hardware.md). The TrueNAS DIMM part is now recorded; only the PCB-specific board revision remains unknown because firmware reports generic DMI strings.

## Services and storage

| Service | Compose file | Persistent data / host path | NAS dependency |
|---|---|---|---|
| Jellyfin | `stacks/jellyfin/compose.yaml` | Target: `/mnt/data/docker-appdata/jellyfin/config`; cache remains `/home/debian/docker/jellyfin/cache` | Reads movies from `/mnt/data/media/movies` |
| Calibre-Web Automated (CWA) | `stacks/cwa/compose.yaml` | Target: `/mnt/data/docker-appdata/cwa/config` and `ingest` | Uses `/mnt/data/media/books` as the library |
| qBittorrent | `stacks/qbittorrent/compose.yaml` | Target: `/mnt/data/docker-appdata/qbittorrent/config` | Reads and writes under `/mnt/data/media` |
| Newt | `stacks/newt/compose.yaml` | `PANGOLIN_ENDPOINT`, `NEWT_ID`, and `NEWT_SECRET` supplied in an untracked `.env` or deployment secret store | Joins the CWA and Jellyfin Docker networks |
| Dockge | `stacks/dockge/compose.yaml` | Target: `/mnt/data/docker-appdata/dockge/data`; stack directory remains `/home/debian/docker` | No direct media mount |

The paths under `/mnt/data/docker-appdata` are the target paths in the tracked Compose copies and the NAS-side Compose copies. The former VM's `/home/debian/docker/` tree was copied to the NAS and compared before its Compose files/live stacks switched to those paths. The former VM was destroyed and VM 200 was recreated, but the new guest has not yet been configured with Docker or NFS. Treat the NAS copy as a recovery copy, but verify it contains the latest required app state before restoring; no post-switch sync was reported. The tracked files are not deployed automatically. Keep Dockge's active stack directory local at `/home/debian/docker` so the Compose files stay available independently of the app-data mount. Current service names, ports, networks, and device mappings remain unchanged.

## NAS layout

Observed NFS exports:

| Dataset path | Docker mountpoint | Consumers | Current protection status |
|---|---|---|---|
| `data/media/movies` | `/mnt/data/media/movies` | Jellyfin, qBittorrent | No snapshots observed at inventory time |
| `data/media/books` | `/mnt/data/media/books` | CWA, qBittorrent | No snapshots observed at inventory time |
| `data/media/documents` | `/mnt/data/media/documents` | Available to Docker host | No snapshots observed at inventory time |
| `data/docker-appdata` | `/mnt/data/docker-appdata` | Docker app-data recovery target | Dataset and read/write NFS share created with OpenTofu (user-reported); UID/GID 1000 and mode 770 verified; NFSv4.2 mount was active via systemd automount on the former VM; Docker tree copied and compared; live app-data mounts had not switched before the VM was destroyed; export has no host allowlist |

The NFS share allow-lists were empty when inspected. The planned `data/backups/homeassistant`, `data/backups/docker-appdata`, and optional `data/backups/proxmox` datasets do not yet exist. See [backup plan](backups.md) and [TrueNAS notes](../truenas/README.md).

## What is authoritative today?

- **Live state:** PVE, HAOS, TrueNAS, and the newly recreated Debian VM 200 at DHCP address `<containers-address>` (user-reported OpenTofu output). Experimental template 9000 remains absent.
- **Docker Compose:** the tracked files under `stacks/` preserve selected configurations for recovery. Debian VM 200 has not yet been configured with Docker or restored services; Dockge was the former manager. Git is not yet the deployment mechanism.
- **TrueNAS:** `truenas/inventory.yaml` records observed storage plus explicitly labeled plans. Four existing media datasets and three NFS shares are imported into local OpenTofu state. `data/docker-appdata` and its read/write NFS share were created with OpenTofu (user-reported); UID/GID 1000 and mode 770 were verified. The NFS share has no host/network allowlist, so any client that can reach TrueNAS can request it. The former Docker tree was copied and compared, but may not include later changes because the stacks had not switched their live bind mounts before VM deletion. TrueNAS state is ignored by Git and needs a secure backup outside the checkout.
- **PVE:** `docs/recovery.md` records observed host and HAOS settings. Debian VM 200 was recreated from the tracked definition; template 9000 remains destroyed and HAOS VM 201 remains managed. The state is ignored by Git and needs a secure backup outside the checkout.
- **Backups:** [backup plan](backups.md) is a design. NAS backup targets, scheduled backups, snapshots, and restore tests remain outstanding.
- **Secrets and state:** live outside Git. See `AGENTS.md` for repository handling rules.
