# Proxmox and Docker recovery

This guide records the observed layout and recovery intent. It is not yet a tested bare-metal recovery procedure; VM backups and data backups still need to be configured.

OpenTofu originally imported VMs 200, 201, and template 9000. On 2026-11-11, the user reported destroying Docker VM 200 and experimental template 9000 (0 added, 0 changed, 2 destroyed), leaving HAOS VM 201 untouched. Later that day, the user reported recreating Docker VM 200 from the tracked OpenTofu definition (1 import, 2 additions, 1 change, 0 destructions). The user then reported `docker_ipv4 = "<containers-address>"`. Docker/NFS host configuration with Ansible is the next step; services have not yet been restored. The state needs a secure backup outside this checkout.

## PVE host

- Proxmox VE 9.2.3 on node `gmktecpve`.
- Management bridge `vmbr0` uses physical interface `nic0`; the host is `<pve-address>/24` with gateway `<gateway>`.
- PVE storage is local to the host: `local` at `/var/lib/vz` and `local-lvm` using thin pool `pve/data`.
- Recreate the iGPU mapping named `iGPU` for the Debian VM.
- See the [hardware inventory](hardware.md) for the observed mini-PC, CPU, RAM, SSD, GPU, and NIC models.
- PVE network, storage, and hardware mappings are not recreated by a Home Assistant or Docker data restore. Record BIOS/IOMMU settings in an offline copy of this guide before a rebuild.

## VMs

| VM | Current definition | Recovery notes |
|---|---|---|
| `200` `docker` | Recreated 2026-11-11; DHCP `<containers-address>` reported by OpenTofu | Debian 13 cloud-image VM created with OpenTofu and native Proxmox Cloud-Init. Run Ansible to configure NFS and Docker, then restore Compose and application state. |
| `201` `haos` | Home Assistant OS, 2 vCPU, 2 GiB RAM, 32 GiB disk, OVMF/Q35, EFI disk, serial socket, USB device `1a86:55d4` | Existing VM remains. For disaster recovery, recreate its hardware definition, install HAOS, then restore a full Home Assistant backup. |
| `9000` `debian13-cloudinit-template` | Destroyed 2026-11-11 | Experimental template; do not rebuild unless a customized golden image later becomes useful. |

### Debian Docker VM rebuild recipe

Recreate VM 200 directly from Debian's rolling Trixie GenericCloud image. The old VM had 4 vCPU, 6 GiB RAM, a 20 GiB disk, `vmbr0`, Cloud-Init, and an iGPU mapping. The new definition uses a 40 GiB root disk and retains the old VM ID and MAC address. The image URL follows `latest`, so future rebuilds may use a newer Debian Trixie image. Use an SSH key published by your GitHub account; keep private keys and API credentials outside Git.

Recommended order:

1. The VM 200 definition in `proxmox/tofu/docker_vm.tf` was applied on 2026-11-11 (user-reported). It follows Debian Trixie's rolling GenericCloud image, uses DHCP on `vmbr0`, retains the former MAC address, and recreates iGPU passthrough. Cloud-Init sets the hostname, imports GitHub SSH keys for `LCernei`, and installs/enables `qemu-guest-agent`.
2. The existing PVE `local` storage was imported into OpenTofu, and `snippets` was added while preserving its other content types and local/shared settings. The user's reported apply completed with 1 import, 2 additions, 1 change, and 0 destructions.
3. OpenTofu's `docker_ipv4` output was corrected to select an address in the LAN CIDR. The user reported the resulting output as `<containers-address>`; use the output rather than hardcoding the address in Ansible inventory.
4. Run [`ansible/docker-host.yml`](../ansible/docker-host.yml). It installs NFS and Docker prerequisites plus Debian's standard `linux-image-amd64` kernel, sets UID/GID 1000 for `debian`, configures all four NFS automounts, installs the Docker startup guard before Docker Engine, installs Docker and Compose from Docker's official Apt repository, and enables the services. Installing the standard kernel does not reboot automatically. After Ansible completes, boot the standard kernel; do not assume the VM selects it by default.
5. User-reported verification confirms Docker is active, Compose is v5.7.0, all four NFS mounts are active over NFSv4.2, and app-data is `1000:1000` mode `770`. PCI passthrough is working: guest `lspci` sees Intel device `8086:46d4` at `00:10.0`. The standard Debian kernel `6.12.116+deb13-amd64` is now running; `modinfo i915` succeeds and `/dev/dri` contains `card0`, `card1`, and `renderD128`. The user confirmed `/dev/dri/by-path/pci-0000:00:10.0-card` points to `card1` and the corresponding render link points to `renderD128`; the tracked Jellyfin Compose file maps those Intel device nodes. After restoring Jellyfin, verify hardware access from inside the container. If kernel logs show missing firmware, add the needed firmware package in Ansible. If TrueNAS is unavailable, Docker must fail to start instead of writing into bare local mountpoint directories.
6. Restore the `debian` account's `/home/debian/docker` stack directory from the tracked Compose files. Restore required app state from `/mnt/data/docker-appdata`; do not copy caches unless useful. The NAS copy was compared before the live stacks switched, so check its freshness before starting services.
7. Restore Newt secrets from a secure source, not Git. Start and verify services one at a time: CWA/books, qBittorrent/media, Jellyfin/movies and iGPU, then Newt and Dockge. Keep Jellyfin cache local and Dockge's stack YAML directory local.
8. After services are stable, configure and test backups. Record the outcome and update the inventory; do not treat the old NAS copy as a verified backup until a restore test succeeds.

The Debian image URL follows `latest`, as requested. The provider checks for upstream size changes and overwrites the cached image file, but the currently running VM disk is not updated; a newly created VM uses the image then available. Ansible installs the Docker package versions available from Docker's stable Apt repository when the playbook runs. This repeats the configuration steps, while package versions can advance over time. Packer is unnecessary for this direct cloud-image rebuild. See Docker's official [Debian installation guide](https://docs.docker.com/engine/install/debian/) for its supported Apt repository.

HAOS VM 201 has a PVE description and tag indicating that a Proxmox Community Script helper was used. The exact script revision and installation options were not captured. The OpenTofu files record the resulting VM hardware; they do not rerun the helper script or install HAOS inside the VM.

## Host and HAOS rebuild order

1. Reinstall PVE and restore the node name, `vmbr0` bridge, management address, and local storage layout.
2. Recreate iGPU mapping `iGPU` and USB passthrough for HAOS; verify BIOS/IOMMU settings.
3. Recreate HAOS VM 201, install HAOS, and restore the latest full Home Assistant backup. The backup does not recreate PVE-level USB passthrough or VM hardware settings.
4. Recreate Docker VM 200 following the Debian rebuild recipe above.
5. Verify Home Assistant and each restored Docker service, then test the backup and recovery path.

## Docker startup guard

Ansible generates `/etc/systemd/system/docker.service.d/10-nas-media.conf` from `truenas_nfs_mounts` in `ansible/vars/nas.yml`, so the Docker dependency tracks the same mountpoint list Ansible writes to `/etc/fstab`. This guard was installed on the former Debian VM; Ansible will recreate it before Docker packages are installed on the replacement. The app-data mount had negotiated NFSv4.2 and passed a UID 1000 write test. If TrueNAS is unavailable, Docker and all containers—including Dockge—should remain down until mounts are established.

## Current service data paths

- TrueNAS NFS: movies at `/mnt/data/media/movies`, books at `/mnt/data/media/books`, and documents at `/mnt/data/media/documents`.
- TrueNAS NFS app-data export: `/mnt/data/docker-appdata` (systemd automount active; manual UID 1000 write test passed; Docker dependency verified on Debian).
- Docker app state was copied from `/home/debian/docker/` to `/mnt/data/docker-appdata/`; `diff -qr` reported no content differences before the NAS-side Compose copies were updated. The old live stacks did not switch their bind mounts before the VM was destroyed, so this NAS tree must be checked for freshness and restored selectively. The tracked and NAS-side Compose copies target `/mnt/data/docker-appdata/<service>/` for CWA config/ingest, Jellyfin config, qBittorrent config, and Dockge data; keep Jellyfin cache and Dockge's stack YAML directory local.
- Compose source in Git: `stacks/<service>/compose.yaml`.

The tracked Compose files point selected app-state bind mounts at the NAS target paths. Keep app data out of Git.
