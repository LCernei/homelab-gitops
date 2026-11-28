# Recovery

How to rebuild the Proxmox host and its guests from this repository, `homelab-secrets` and the backups on TrueNAS. Keep an offline copy of this guide, including the BIOS settings.

**Tested:** the Proxmox reinstall from the unattended ISO and the OpenTofu host layer (2026-11-27); HAOS VM recreation and restore from its TrueNAS backup (2026-11-27, user-reported); the containers VM install with nixos-anywhere and an app-config restore from the old mirror (2026-11-28); a restic restore of one app's config and a restore of the live Komodo database from a dump (2026-11-28); the Docker mount guard (2026-11-28).
**Not tested:** a full containers VM rebuild that restores everything from restic onto an empty data disk (the sequence below), OpenTofu state reconstruction for the new host, and loss of TrueNAS itself.

## What you need

- A laptop with checkouts of `homelab-gitops` and `homelab-secrets` side by side, and the devenv shell of this repo (OpenTofu, sops, age, nixos-anywhere).
- The admin age key (`~/.config/sops/age/keys.txt`), backed up in Bitwarden. It decrypts everything in `homelab-secrets`, including the containers VM's SSH host key, and so its sops identity.
- The HAOS backup emergency kit, in Bitwarden.
- GitHub access to both repositories.
- TrueNAS intact: it holds the HAOS backups, the restic repository and the media. If TrueNAS is lost too, rebuild it first; this repository only re-imports surviving NAS objects (see [OpenTofu state recovery](opentofu-state-recovery.md)).

## Order

1. Reinstall Proxmox VE from the unattended ISO.
2. Apply the OpenTofu host layer.
3. Recreate HAOS VM 201 and restore its backup.
4. Recreate containers VM 200, install NixOS, restore app data.
5. Verify, then run a final `tofu plan` that shows no changes.

## 1. Proxmox host

Build the ISO and install as described in [`proxmox/install/README.md`](../proxmox/install/README.md). The answer file sets node `pve`, the management address `<pve-address>/24` with gateway and DNS `<gateway>`, a ZFS root and systemd-boot, and authorizes the laptop's SSH key for root. `first-boot.sh` creates the `tofu@pve` API token in `/root/tofu-token.json`: copy it into `homelab-secrets/proxmox.yaml`, then delete the file. It also blacklists `i915`/`xe` and binds the iGPU to `vfio-pci`. Reboot once after first boot: on PVE 9.3 the host's `i915` crashed while probing the iGPU and hung the VM 200 start.

Host facts:

- Hardware: GMKtec NucBox G3 Plus; see the [hardware inventory](hardware.md).
- Bridge `vmbr0` on `enp3s0` (the installer keeps the kernel name; the old host used `nic0`).
- Storage `local` (`/var/lib/vz`, with `snippets` and `import` added by OpenTofu) and `local-zfs`.
- PCI mapping `iGPU`: `8086:46d4` at `0000:00:02.0`, IOMMU group 0, subsystem `0301:02f3`. USB mapping `haos-radio`: `1a86:55d4` by device ID.

### BIOS settings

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

VT-d has no visible option in this setup UI; it is on, as shown by working iGPU passthrough. Confirm with `dmesg | grep -e DMAR -e IOMMU`; check temperatures with `sensors` and `smartctl -a /dev/nvme0`.

## 2. OpenTofu host layer

Follow [`proxmox/tofu/README.md`](../proxmox/tofu/README.md), "After a reinstall": start with empty state, plan only the host layer with `-target`, and expect 5 imports plus additions or in-place updates. Stop on any replacement or on a change to the `vmbr0` address, gateway or ports.

## 3. HAOS VM 201

1. Download and decompress the HAOS KVM image, set `TF_VAR_haos_image_path`, and plan with `-target=proxmox_virtual_environment_vm.haos`: expect two additions (image, VM). Apply.
2. Open `http://<haos-address>:8123` and restore the latest backup from TrueNAS (`/mnt/data/backups/homeassistant`) during onboarding, using the key from the emergency kit.
3. Check the radio dongle (USB mapping `haos-radio`) and the integrations.
4. Unset `TF_VAR_haos_image_path`; the next plan removes only the uploaded image.

The backup restores Home Assistant's configuration and apps, not the VM hardware: that comes from `haos_vm.tf`. Network storage setup is in [backups](backups.md#home-assistant-os).

## 4. Containers VM 200

### Create the VM

Plan the rest of `proxmox/tofu` without `-target`. On a fresh host, expect three additions: the Debian cloud image, the Cloud-Init snippet and VM 200. The Debian image boots once as the nixos-anywhere bootstrap; Cloud-Init creates the `debian` user with the GitHub SSH keys. `prevent_destroy` and `ignore_changes` on the bootstrap inputs keep a newer image or snippet from replacing the VM later.

### Data disk

- **New data disk** (VM recreated): format it once from the Debian bootstrap, before installing NixOS:
  `sudo mkfs.ext4 -L appdata /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1`
- **Existing data disk** (only the OS disk is reinstalled): do not format it. disko only touches `scsi0`, so `/srv` keeps all app data and the restic restore below is not needed.

### Install NixOS

From this repository on the laptop, with the pre-generated SSH host key so the VM keeps its sops identity:

```sh
d=$(mktemp -d); install -d -m 755 "$d/etc/ssh"
(cd ../homelab-secrets && sops decrypt --extract '["ssh_host_ed25519_key"]' bootstrap.yaml) > "$d/etc/ssh/ssh_host_ed25519_key"
(cd ../homelab-secrets && sops decrypt --extract '["ssh_host_ed25519_key_pub"]' bootstrap.yaml) > "$d/etc/ssh/ssh_host_ed25519_key.pub"
chmod 600 "$d/etc/ssh/ssh_host_ed25519_key"
nixos-anywhere --flake .#containers --extra-files "$d" debian@<containers-address>
shred -u "$d/etc/ssh/ssh_host_ed25519_key"; rm -rf "$d"
```

After the reboot, check: `systemctl --failed` is empty, `findmnt /srv` shows the data disk, the media automounts work, and `/run/compose-env/` holds the env files. Later changes deploy with `nixos-rebuild switch --flake .#containers --target-host root@<containers-address>`.

If git over SSH to GitHub hangs while fetching the private `secrets` input, use the local checkout at the locked commit: `--override-input secrets path:../homelab-secrets`.

### Restore app data from restic

Untested as a whole sequence; each step was tested on its own on 2026-11-28. On first boot, `komodo.service` starts Core, Periphery and an empty MongoDB, and there are no app Stacks yet, so no app writes to `/srv/appdata`. As root on the VM:

```sh
CF=$(systemctl show -p ExecStart komodo | grep -o -e "--file [^ ]*" | cut -d" " -f2)
docker compose --project-name komodo --file "$CF" --project-directory /srv/appdata/komodo down
restic-appdata snapshots
restic-appdata restore latest --target /          # /srv/appdata, without mongo/ and caches
find /srv/appdata/{cwa,jellyfin,qbittorrent} \( ! -user 1000 -o ! -group 1000 \) | head   # expect nothing
systemctl restart komodo                           # empty MongoDB, restored keys
```

Then restore the Komodo database from the newest folder in `/srv/appdata/komodo/backups` with the [database restore commands](nixos-containers-plan.md#komodo-database-restore). That brings back the Stacks, the Resource Sync, Procedures and the user. Deploy the Stacks one at a time from the Komodo UI (`http://<containers-address>:9120`): CWA, qBittorrent, Jellyfin, Newt.

Fallback without a database dump: log in with the initial admin password from `homelab-secrets`, create the Resource Sync `homelab-gitops` by hand (settings in [Komodo layout](komodo-layout.md#resource-sync)), run it, and deploy the Stacks.

### Verify

- Each app's UI works; Newt shows as connected in Pangolin, and routes work from outside the LAN.
- Jellyfin: VA-API works in the container (`renderD128`, iHD driver); a transcode uses the GPU.
- `systemctl start restic-backups-appdata` succeeds, and a new snapshot appears.

## Mount guard

Docker requires `/srv` and the media NFS mounts (`RequiresMountsFor`, `nixos/modules/docker.nix`). If TrueNAS or the data disk is unavailable at boot, Docker and Komodo stay down while SSH still works (`/srv` and the NFS mounts are `nofail`). Bring the mount back, then `systemctl start docker komodo`. If a mount drops while Docker runs, systemd stops `dockerd`; with `live-restore`, the containers keep running against the hung NFS mount, not the local directory. Test procedure: [Testing the mount guard](nixos-containers-plan.md#testing-the-mount-guard).

Komodo Periphery bind-mounts the Docker socket file. When `docker.socket` restarts, `komodo-periphery-reconnect.service` restarts Periphery if it still holds the old socket. The fix is in `nixos/modules/komodo.nix`; deploying and testing it is still open (`TASKS.md`). Until then, run `docker restart komodo-periphery` by hand after a socket restart.

## OpenTofu state

State is local and ignored by Git. If it is lost, re-import the surviving objects instead of applying from empty state: [OpenTofu state recovery](opentofu-state-recovery.md). The procedure for the reinstalled Proxmox host is not written or tested yet.
