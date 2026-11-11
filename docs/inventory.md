# Homelab inventory

This is a compact orientation guide for people and automation working in this repository. It describes the last inspected layout; confirm live state before relying on it for a change.

## Hosts

| System | Address/name | Role | State and recovery notes |
|---|---|---|---|
| Proxmox VE | `<pve-address>`, node `gmktecpve` | Hypervisor for HAOS and guests | PVE 9.2.3. Debian template 9000 remains destroyed. HAOS VM 201 remains. VM 200 was recreated on 2026-11-11 (user-reported OpenTofu apply). Local state needs a secure backup. |
| Debian VM | VM 200; live name is the legacy value; target PVE name and guest hostname at next recreation: `containers` | Container services host | The current guest was created from Debian Trixie's `genericcloud` image. OpenTofu/Cloud-Init now define the next build with Debian's `generic` image and PVE/guest name `containers`. The user plans to recreate the VM; these repository edits have not renamed the live guest. Guest `free -h` reported 5.5 GiB available from 5.8 GiB and no swap. Ansible completed successfully (user-reported). Docker Engine was active, Compose v5.7.0, all required NFSv4.2 mounts verified, and app-data permissions `1000:1000`/`770`. Intel iGPU PCI device `8086:46d4` is visible in the guest. The standard Debian kernel `6.12.116+deb13-amd64` was running; PCI path `00:10.0` maps to `/dev/dri/card1` and `/dev/dri/renderD128` (user-reported). Confirm hardware access after restoring Jellyfin. |
| Home Assistant OS VM | VM 201 on PVE | Home automation | Restore through HAOS backup procedures after recreating VM hardware. The HAOS VM definition and USB passthrough are PVE-level concerns. |
| TrueNAS SCALE | `truenas.local` | NFS media storage and planned backup target | SCALE 25.10.4, pool `data`. Existing media datasets and NFS exports are inventoried under `truenas/`; backup datasets and backup jobs are planned, not configured. |

Technitium DNS, a local reverse proxy, TrueCommand, and an identity provider are planned; none is recorded as deployed. See the [roadmap](roadmap.md) for how they fit together and for the DNS bootstrap dependency to avoid.

Observed physical host hardware is recorded in the [hardware inventory](hardware.md). The TrueNAS DIMM part is now recorded; only the PCB-specific board revision remains unknown because firmware reports generic DMI strings.

## Services and storage

| Service | Compose file | Persistent data / host path | NAS dependency |
|---|---|---|---|
| Jellyfin | `containers/jellyfin/compose.yaml` | Config: `/mnt/data/containers/jellyfin/config`; cache and Trickplay: `./cache` and `./trickplay` beside the Compose file | Reads movies from `/mnt/data/media/movies` |
| Calibre-Web Automated (CWA) | `containers/cwa/compose.yaml` | Target: `/mnt/data/containers/cwa/config` and `ingest` | Uses `/mnt/data/media/books` as the library |
| qBittorrent | `containers/qbittorrent/compose.yaml` | Target: `/mnt/data/containers/qbittorrent/config` | Reads and writes under `/mnt/data/media` |
| Newt | `containers/newt/compose.yaml` | Ansible Vault delivery is implemented; Ansible writes an ignored `.env` on the VM. Actual Vault values and password are not yet provisioned. | Joins the CWA and Jellyfin networks |
| Dockge | `containers/dockge/compose.yaml` | App data: `/mnt/data/containers/dockge/data`; stacks directory: `/mnt/data/containers` | Reference definition retained for now; no live change made |

The Compose files use `/mnt/data/containers` for persistent app data. `data/containers` is mounted there over NFSv4.2 with UID/GID 1000 and mode 770. The user moved the service data directories; a read-only comparison showed them only in the destination, and no services were running. The old dataset and share were removed through the user-reported TrueNAS OpenTofu apply; a read-only check confirmed the old dataset no longer exists. The tracked files are not deployed automatically. Jellyfin's `./cache` and `./trickplay` paths resolve beside the Compose file; from the Git checkout these are local VM storage. Trickplay is separate from the NAS-backed `/config` path and can be regenerated. Dockge's Compose reference is retained for now; no live change was made.

## NAS layout

Observed NFS exports:

| Dataset path | Container host mountpoint | Consumers | Current protection status |
|---|---|---|---|
| `data/media/movies` | `/mnt/data/media/movies` | Jellyfin, qBittorrent | No snapshots observed at inventory time |
| `data/media/books` | `/mnt/data/media/books` | CWA, qBittorrent | No snapshots observed at inventory time |
| `data/media/documents` | `/mnt/data/media/documents` | Available to container host | No snapshots observed at inventory time |
| `data/containers` | `/mnt/data/containers` | Container app data | Mounted over NFSv4.2; UID/GID 1000 and mode 770 verified. Read/write export has no host allowlist. Data moved; services are not yet running. |

The NFS share allow-lists were empty when inspected. The planned `data/backups/homeassistant`, `data/backups/containers`, and optional `data/backups/proxmox` datasets do not yet exist. See [backup plan](backups.md) and [TrueNAS notes](../truenas/README.md).

## What is authoritative today?

- **Live state:** PVE, HAOS, TrueNAS, and Debian VM 200 at DHCP address `<containers-address>` (user-reported OpenTofu output). The next recreation is intended to use the PVE name and hostname `containers`. Experimental template 9000 remains absent.
- **Compose:** the tracked files under `containers/` preserve selected configurations for recovery. Docker Engine, Ansible host configuration, and the NFS mounts are active on Debian (user-reported); the tracked definitions remain recovery/reference copies, and Git is not yet the deployment mechanism. Dockge's reference definition is retained for now; no live change was made.
- **TrueNAS:** `truenas/inventory.yaml` records observed storage plus explicitly labeled plans. The container data dataset and read/write NFS share are configured; UID/GID 1000 and mode 770 are verified. The NFS share has no host/network allowlist, so any client that can reach TrueNAS can request it. The user reports removing the former empty dataset and share with OpenTofu; a read-only check confirmed the dataset is absent. TrueNAS state is ignored by Git and needs a secure backup outside the checkout.
- **PVE:** `docs/recovery.md` records observed host and HAOS settings. Debian VM 200 is live; its next recreation is defined in Git with the name `containers`. Template 9000 remains destroyed and HAOS VM 201 remains managed. The state is ignored by Git and needs a secure backup outside the checkout.
- **Backups:** [backup plan](backups.md) is a design. NAS backup targets, scheduled backups, snapshots, and restore tests remain outstanding.
- **Secrets and state:** live outside Git. See `AGENTS.md` for repository handling rules.
