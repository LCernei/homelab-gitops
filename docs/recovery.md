# Proxmox and container services recovery

This guide records the observed layout and recovery intent. It is not yet a tested bare-metal recovery procedure. Manual container config mirrors have completed successfully (user-reported 2026-11-12); the user also reports a successful manual app-config restore by copying files back. HAOS backup setup and a successful backup to TrueNAS are user-confirmed (2026-11-13). HAOS automatic backups run weekly with three retained copies, plus occasional manual backups (user-confirmed). HAOS recovery is accepted without a restore test (user decision 2026-11-13); no restore was performed. VM backups and Komodo restore testing remain unconfirmed.

OpenTofu originally imported VMs 200, 201, and template 9000. On 2026-11-11, the user reported destroying VM 200 and experimental template 9000 (0 added, 0 changed, 2 destroyed), leaving HAOS VM 201 untouched. Later that day, the user reported recreating VM 200 from the tracked OpenTofu definition (1 import, 2 additions, 1 change, 0 destructions), with DHCP address `<containers-address>`. The live guest still has its previous name; the user plans to recreate it again using the updated definition, which sets both the Proxmox VM name and guest hostname to `containers`. Host configuration and NAS mounts are managed with Ansible. Selected app data was moved to `data/containers`; the user reports applying the TrueNAS cleanup. The tracked Compose definitions now target local configuration directories beside CWA, Jellyfin, qBittorrent, and Komodo compose files, and the user reported a successful local-to-NAS config mirror on 2026-11-12. A manual app-config restore was also reported successful; the specific app, migration completeness, and current status of every service were not separately confirmed. The user chooses [state reconstruction by importing surviving live resources](opentofu-state-recovery.md) instead of external OpenTofu state backups; this full workflow remains untested.

## PVE host

- Proxmox VE 9.2.3 on node `gmktecpve`.
- Management bridge `vmbr0` uses physical interface `nic0`; the host is `<pve-address>/24` with gateway and DNS server `<gateway>` (router).
- PVE storage is local to the host: `local` at `/var/lib/vz` and `local-lvm` using thin pool `pve/data`.
- Recreate the iGPU mapping named `iGPU` for the Debian VM. It is declared in [`proxmox/tofu/hardware_mappings.tf`](../proxmox/tofu/hardware_mappings.tf), captured read-only on 2026-11-27: `8086:46d4`, path `0000:00:02.0`, IOMMU group 0, subsystem `0301:02f3`. The old host needed no IOMMU cmdline or vfio module overrides. On the reinstalled host (PVE 9.3, kernel 7.0.14) `i915` crashed in its probe and the VM 200 start hung, so `proxmox/install/first-boot.sh` now blacklists `i915`/`xe` and binds the iGPU to `vfio-pci` at boot (reboot after first boot). HAOS uses a raw USB passthrough `usb0: host=1a86:55d4` (no USB mapping exists).
- See the [hardware inventory](hardware.md) for the observed mini-PC, CPU, RAM, SSD, GPU, and NIC models.
- PVE network, storage, and hardware mappings are not recreated by a Home Assistant or container-data restore. Keep an offline copy of this guide, including the BIOS settings below, before a rebuild.

### BIOS settings (GMKtec NucBox G3 Plus)

AMI Aptio, BIOS `G3_Plus` built 2024-11-06; Intel N150 (4 E-cores), 16 GiB at 3200 MHz, Crucial T500 500 GB NVMe, Intel I226-V NIC. Reviewed from photos and set by the user on 2026-11-27. Everything not listed stays at its default.

| Location | Setting | Value | Why |
|---|---|---|---|
| Main | Power Limit Select | Balance (PL1 6 W, PL2 15 W / 28 s) | Quiet and cool 24/7. Switch to High Performance if long jobs are CPU-bound. |
| Boot | Setup Prompt Timeout | 2 (was 1) | Time to press Del/F7 on a headless box. |
| Boot | Quiet Boot | Disabled | Shows POST messages. |
| Boot | Fast Boot | Disabled | Keeps USB available for installer and setup. |
| Boot | Boot order | Proxmox entry first after install | Use the one-time boot menu (F7) for the installer. |
| Security | Admin / User password, TCG (OPAL) drive password | None | A user or drive password blocks unattended boot after power loss. |
| Security | Secure Boot | Disabled (user-confirmed 2026-11-27) | Required for systemd-boot on the ZFS install; with Secure Boot on, PVE falls back to shim + GRUB. |
| Advanced | Wake on Power (Automatic On) | S0 State (was S5) | Powers on after power loss. |
| Advanced | USB Boot / Wake on LAN | Enabled / Enabled | Installer and recovery; harmless. |
| Advanced → CPU Configuration | Intel VMX Virtualization | Enabled | Required for VMs. |
| Advanced → Power & Performance | SpeedStep, Speed Shift (HWP), Turbo, C-states, package C-state limit Auto; GT RC6 Enabled | Defaults | Low idle power; full iGPU turbo for Jellyfin. |
| Advanced → Hardware Monitor | Smart Fan 1 | Automatic: off < 35 °C, start 60 °C at PWM 65, full 85 °C, slope 4 | Default. Lower the start temperature to 50 °C if the host idles above ~60 °C or the NVMe exceeds ~70 °C under load. |
| Advanced → Thermal | Tcc Activation Offset 12; DPTF Disabled | Defaults | Throttles at about 93 °C; DPTF is unused on Linux. |
| Advanced → PCH-FW | ME State Enabled; PTT default | Defaults | |
| Advanced | CSM, PCI Subsystem (Re-Size BAR Enabled, BME DMA Mitigation Disabled), ASPM | Defaults | No ASPM option in PCI Subsystem; the I226-V link has been stable. |

VT-d has no visible option in this setup UI; it is on, as shown by working iGPU passthrough. After the reinstall, confirm with `dmesg | grep -e DMAR -e IOMMU`, and check temperatures with `sensors` and `smartctl -a /dev/nvme0`. The BIOS setup screen showed a CPU temperature of 72 °C, but the CPU never idles there.

## VMs

| VM | Current definition | Recovery notes |
|---|---|---|
| `200` | Existing live name is being retired; next-recreation target PVE name and guest hostname: `containers` | Debian 13 cloud-image VM created with OpenTofu and native Proxmox Cloud-Init. Recreate it from the updated definition, run Ansible to configure NFS and the container runtime, then restore Compose and application state. |
| `201` `haos` | Home Assistant OS, 2 vCPU, 2 GiB RAM, 32 GiB disk, OVMF/Q35, EFI disk, serial socket, USB device `1a86:55d4` | Existing VM remains. For disaster recovery, recreate its hardware definition, install HAOS, then restore a full Home Assistant backup. |
| `9000` `debian13-cloudinit-template` | Destroyed 2026-11-11 | Experimental template; do not rebuild unless a customized golden image later becomes useful. |

### Debian containers VM rebuild recipe

Recreate VM 200 directly from Debian's rolling Trixie `generic` cloud image. It is still a Cloud-Init image, but uses Debian's standard kernel, which includes broader hardware-driver support than the `genericcloud` kernel. The live VM was created from `genericcloud`; changing the image URL in OpenTofu affects future VM creation and does not change its current disk. The new definition sets the Proxmox name and guest hostname to `containers`, uses a 40 GiB root disk, and retains the old VM ID and MAC address. The image URL follows `latest`, so future rebuilds may use a newer Debian Trixie image. Use an SSH key published by your GitHub account; keep private keys and API credentials outside Git.

Recommended order:

1. The current VM 200 was created from the Trixie `genericcloud` image. The OpenTofu source now points to Trixie's rolling `generic` cloud image and sets both names to `containers`; it retains Cloud-Init while using the standard kernel. The build uses DHCP on `vmbr0`, retains the former MAC address, and recreates iGPU passthrough. Cloud-Init imports GitHub SSH keys for `LCernei` and installs/enables `qemu-guest-agent`.
2. The existing PVE `local` storage was imported into OpenTofu, and `snippets` was added while preserving its other content types and local/shared settings. The user's reported apply completed with 1 import, 2 additions, 1 change, and 0 destructions.
3. OpenTofu's guest-IP output selects an address in the LAN CIDR. The former output returned `<containers-address>`; use `containers_ipv4` rather than hardcoding the address in Ansible inventory.
4. Run [`ansible/containers-host.yml`](../ansible/containers-host.yml) for host management. It installs NFS and Docker prerequisites plus Debian's standard `linux-image-amd64` kernel, sets UID/GID 1000 for `debian`, mounts `data/containers` at `/mnt/data/containers` along with the media exports, installs the service mount guard before Docker Engine, installs Docker and Compose from Docker's official Apt repository, and enables the services. The standard kernel package is already part of the generic image, but Ansible ensures it is installed. Installing a kernel does not reboot automatically. The existing VM needed a one-time GRUB kernel selection because it was created from `genericcloud`; a fresh generic image should start with its standard kernel.
5. User-reported verification confirms Docker is active, Compose is v5.7.0, all four NFS mounts are active over NFSv4.2, and app-data is `1000:1000` mode `770`. PCI passthrough is working: guest `lspci` sees Intel device `8086:46d4` at `00:10.0`. The standard Debian kernel `6.12.116+deb13-amd64` is now running; `modinfo i915` succeeds and `/dev/dri` contains `card0`, `card1`, and `renderD128`. The user confirmed `/dev/dri/by-path/pci-0000:00:10.0-card` points to `card1` and the corresponding render link points to `renderD128`; the tracked Jellyfin Compose file maps those Intel device nodes. After restoring Jellyfin, verify hardware access from inside the container. If kernel logs show missing firmware, add the needed firmware package in Ansible. If TrueNAS is unavailable, Docker must fail to start instead of writing into bare local mountpoint directories.
6. From the controller checkout, run [`ansible/containers-bootstrap.yml`](../ansible/containers-bootstrap.yml) with `--ask-vault-pass`. It copies the controller's `bootstrap/` manager Compose definitions and environment examples (Komodo and Dockge), prepares `/home/debian/bootstrap/komodo` and its `.env` from the existing `containers_secrets.komodo` mapping. A VM Git checkout is not required. If restoring an existing Komodo installation, restore its stopped MongoDB data, shared keys, and local backup files into this bootstrap before starting it; preserve the same database password values in Vault. Start its init service, then the stack. See the [layout and migration guide](komodo-layout.md).
7. In Komodo, configure one shared Repo at `/home/debian/homelab-gitops` and clone it. Run [`ansible/containers-apps.yml`](../ansible/containers-apps.yml) with `--ask-vault-pass` from the controller to prepare `ingress` and the app `.env` files. It scans only `containers/`; manager definitions under `bootstrap/` remain separate. Ansible does not deploy stacks or move data. Keep Komodo's Stack Environment field empty to preserve Vault-generated `.env` files.
8. Restore and verify each app's local data beside its Compose file under the shared checkout, with the same service/project names and NAS media paths. CWA, qBittorrent, Jellyfin, and TREK prepare local paths with `docker compose run --rm init-permissions` before restoring data. Start one app at a time through linked-Repo Komodo Stacks: CWA/books, qBittorrent/media, Jellyfin/movies and iGPU, TREK if adopted, then Newt. CWA ingest stays local and excluded from backups; Jellyfin cache/Trickplay are regenerable. Dockge is a retained reference only; its data remains `./data`, and its stacks bind points at `/home/debian/homelab-gitops/containers`. Avoid managing the same stack with both Dockge and Komodo. Existing VM data migration is user-operated and not performed by these playbooks.
9. After services are stable, configure and test backups. Record the outcome and update the inventory; do not treat app data stored on the same NAS as a verified backup until a restore test succeeds.

The Debian image URL follows `latest`, as requested, using the [GWDG mirror](https://ftp5.gwdg.de/pub/linux/debian/debian-cloud-image/cloud/trixie/latest/debian-13-generic-amd64.qcow2). PVE's URL-metadata endpoint returned the expected filename, `application/octet-stream`, and size `418.50 MiB` for this URL (user-reported). The provider checks for upstream size changes and overwrites the cached image file, but the currently running VM disk is not updated; a newly created VM uses the image then available. Ansible installs the Docker package versions available from Docker's stable Apt repository when the playbook runs. This repeats the configuration steps, while package versions can advance over time. Packer is unnecessary for this direct cloud-image rebuild. See Docker's official [Debian installation guide](https://docs.docker.com/engine/install/debian/) for its supported Apt repository.

HAOS VM 201 has a PVE description and tag indicating that a Proxmox Community Script helper was used. The exact script revision and installation options were not captured. The OpenTofu files record the resulting VM hardware; they do not rerun the helper script or install HAOS inside the VM.

## Host and HAOS rebuild order

1. Reinstall PVE and restore the node name, `vmbr0` bridge, management address, and local storage layout.
2. Recreate iGPU mapping `iGPU` and USB passthrough for HAOS; verify BIOS/IOMMU settings.
3. Recreate HAOS VM 201, install HAOS, and restore the latest full Home Assistant backup. The backup does not recreate PVE-level USB passthrough or VM hardware settings.
4. Recreate Debian VM 200 following the rebuild recipe above.
5. Verify Home Assistant and each restored container service, then test the backup and recovery path.

## NAS mount startup guard

Ansible generates `/etc/systemd/system/docker.service.d/10-nas-media.conf` from entries marked `container_host_required` in `truenas_nfs_mounts` in `ansible/vars/nas.yml`. The app-data and media mounts are required. If TrueNAS is unavailable, Docker and its container workloads should remain down until required mounts are established.

## Current service data paths

- TrueNAS NFS: movies at `/mnt/data/media/movies`, books at `/mnt/data/media/books`, and documents at `/mnt/data/media/documents`.
- TrueNAS NFS export `data/containers` is mounted on Debian at `/mnt/data/containers` over NFSv4.2, with UID/GID 1000 and mode 770. The user moved all five service directories; a read-only comparison found them only in the destination at that time. No containers were running during that verification. The user reports that the old empty dataset and share were removed with OpenTofu, and the dataset's absence was confirmed by a read-only check.
- The tracked Compose definitions target local config directories beside the CWA, Jellyfin, qBittorrent, and Komodo Compose files. One-shot Compose permission services create the local directories and set ownership before app startup. The user reported a successful config mirror from local CWA/Jellyfin/qBittorrent folders to `/mnt/data/containers/<service>/config` on 2026-11-12; these destinations now mirror local state rather than preserve independent migration originals. Verify each app and test a restore before relying on these copies. CWA ingest uses local `./ingest` and is intentionally excluded from backups. Dockge app data targets local `./data` beside its Compose file; this reference change has not been deployed. Komodo database backups target local `./backups` beside its Compose file; existing dumps are included in the NAS mirror scope, but generation and recovery remain unverified. Optional Dockge data is mirrored from `/home/debian/bootstrap/dockge/data/`.
- Jellyfin's cache is in `./cache`; Trickplay is under `./config/data/trickplay`. Both are regenerable. Verify the service restore before considering the migration complete.
- Compose source in Git: `containers/<service>/compose.yaml` for apps; `bootstrap/komodo/compose.yaml` and `bootstrap/dockge/compose.yaml` for managers.

The tracked Compose files use local bind mounts for selected app configuration and CWA ingest, and NFS mounts for shared media. Keep runtime app state out of Git.
