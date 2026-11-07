# Proxmox and Docker recovery

This guide records the currently inspected layout. It is not yet a tested bare-metal recovery procedure; VM backups and data backups still need to be configured.

Import-first OpenTofu definitions for the three existing Proxmox guests are in [`proxmox/tofu/`](../proxmox/tofu/README.md). They were initialized and validated locally. The initial live plan found two unintended Docker VM configuration differences; HCL now preserves the observed PCI ROM and startup delay. The reviewed follow-up plan had three imports and three provider-only guest-agent IP lookup updates, with no Proxmox VM configuration changes. It was applied on 2026-11-07; all three guests are now recorded in local state, and a subsequent plan reported no changes. The state needs a secure backup outside this checkout. See the [Proxmox OpenTofu guide](../proxmox/tofu/README.md).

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
| `200` `docker` | Debian 13, 4 vCPU, 6 GiB RAM, 20 GiB disk, `vmbr0`, cloud-init, iGPU mapping | Recreate from a Debian 13 cloud-init template, configure Docker and NFS mounts, then restore app data and deploy Compose from this repo. |
| `201` `haos` | Home Assistant OS, 2 vCPU, 2 GiB RAM, 32 GiB disk, OVMF/Q35, EFI disk, serial socket, USB device `1a86:55d4` | Recreate the VM hardware definition, install HAOS, then restore a full Home Assistant backup. |
| `9000` `debian13-cloudinit-template` | Debian 13 cloud-init template, 2 vCPU, 2 GiB RAM, 3 GiB disk | The template is stored on local PVE storage and must be recreated after a PVE host loss. |

### Debian cloud-init template source

VM 9000 is the live template on Proxmox storage `local-lvm` (the PVE host's single NVMe); the imported disk volume was reported as `base-9000-disk-0`. Its imported hardware definition is in [`proxmox/tofu/vms.tf`](../proxmox/tofu/vms.tf). That resource describes the VM shell, but it does **not** contain the Debian operating-system image or enough information to rebuild its disk from scratch. Creating the resource from the current HCL alone would create an empty 3 GiB disk, not a bootable Debian template.

The exact base image URL/file, release or build date, checksum, and template creation procedure were not captured during inspection. Treat those as unknown; do not assume the imported resource makes the template reproducible. Before relying on this template for disaster recovery, record its Debian cloud image source and SHA-256, architecture/format, how it is attached/imported into PVE, and any non-secret package or guest-agent customization. Keep passwords and SSH private keys outside Git; document only the cloud-init mechanism and placeholder-based settings.

There is currently no cloud-init script or user-data file in this repository. The `initialization` block in `proxmox/tofu/vms.tf` only describes the Cloud-Init drive attached to VM 9000; it does not provide the rendered user-data. A `qm config 9000 | grep '^cicustom:'` check returned no output, so the VM does not reference a custom Cloud-Init snippet. Its PVE-native Cloud-Init fields and generated user-data have not yet been inspected. On PVE, `qm config 9000` shows native Cloud-Init settings, while `qm cloudinit dump 9000 user` displays the generated user-data. Review output locally because it can contain account details or SSH keys. If a future `cicustom` setting points to a file, that file is on the referenced PVE storage (for example, a `local:snippets/...` reference), not in this Git repo. See Proxmox's [Cloud-Init documentation](https://pve.proxmox.com/pve-docs/pve-admin-guide.pdf).

The user inspected and provided the generated user-data for VM 9000:

```yaml
#cloud-config
hostname: debian13-cloudinit-template
manage_etc_hosts: true
fqdn: debian13-cloudinit-template
chpasswd:
  expire: false
users:
  - default
package_upgrade: true
```

This sets the hostname/FQDN, keeps `/etc/hosts` managed, retains the image's default user, and asks cloud-init to upgrade packages at first boot. It contains no custom package list, shell commands, or SSH keys. Because `package_upgrade: true` uses whatever package updates are available at boot time, a rebuild may not produce byte-for-byte identical software without also recording/pinning the Debian image and package versions.

The user recalls that the template may have started as a mostly blank Debian image and that setup was done manually. This is not yet verified. The generated Cloud-Init data above does not capture manual changes made inside the template's OS disk, so it is not a complete rebuild recipe.

Once those inputs are known, store the rebuild definition under `proxmox/tofu/` (for example, use the provider's download-file resource for a pinned Debian cloud image, then define the template disk/VM), and keep this recovery section as the human-readable procedure. Packer is optional if you later need a customized golden image; it is unnecessary for simply reproducing an unmodified Debian cloud image.

HAOS VM 201 has a PVE description and tag indicating that a Proxmox Community Script helper was used. The exact script revision and installation options were not captured. The OpenTofu files record the resulting VM hardware; they do not rerun the helper script or install HAOS inside the VM.

## Rebuild order

1. Reinstall PVE and restore the node name, `vmbr0` bridge, management address, and local storage layout.
2. Recreate iGPU mapping `iGPU` and USB passthrough for HAOS; verify BIOS/IOMMU settings.
3. Recreate the Debian 13 cloud-init template and VM 200, then install Docker and restore its NFS mount configuration.
4. Recreate HAOS VM 201, install HAOS, and restore the latest full Home Assistant backup. The backup does not recreate PVE-level USB passthrough or VM hardware settings.
5. Restore required Docker app data to `/home/debian/docker/`, check that all required NFS mounts are active, and deploy the Compose definitions in `stacks/`.
6. Verify Home Assistant, Jellyfin, Calibre-Web Automated, qBittorrent, Newt, and Dockge.

## Docker startup guard

`systemd/docker.service.d/10-nas-media.conf` requires all three TrueNAS media mounts before Docker starts. The Debian VM already has `x-systemd.automount` entries for movies, books, and documents. The drop-in has been installed and systemd reloaded; Docker was not restarted during setup. A planned restart is still needed to validate the dependency. If TrueNAS is unavailable at startup, Docker and all containers—including Dockge—remain down until the mounts can be established.

## Current service data paths

- TrueNAS NFS: movies at `/mnt/data/media/movies`, books at `/mnt/data/media/books`, and documents at `/mnt/data/media/documents`.
- Docker app state: `/home/debian/docker/<service>/` on the Debian VM.
- Compose source in Git: `stacks/<service>/compose.yaml`.

The tracked Compose files preserve the existing app-state paths. Keep app data out of Git.
