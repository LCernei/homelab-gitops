# Plan: reinstall Proxmox VE declaratively

Status: **planned** (2026-11-27). Nothing in this document is applied. The old host is broken and shut down (user-reported 2026-11-27): HAOS and all container apps are offline until Phase 3. Companion to the [NixOS containers plan](nixos-containers-plan.md), which covers the inside of VM 200.

## Goals

- A PVE reinstall becomes: boot a prepared ISO, wait, run `tofu apply`, restore guests. No hand-edited host config.
- Every host setting lives in this repo (answer file + OpenTofu); every host secret lives in the private `homelab-secrets` repo.
- The host stays stock: no custom kernel parameters, modules or packages beyond what OpenTofu can manage through the API.

## Layers

| Layer | Tool | What it covers |
|---|---|---|
| 1. Install | PVE automated installer, `proxmox/install/answer.toml` (prepared with `proxmox-auto-install-assistant`) | Disk and filesystem, hostname/FQDN, static network, timezone, keyboard, root password hash, root SSH keys |
| 2. First boot | `[first-boot]` hook script in the ISO (`proxmox/install/first-boot.sh`) | Minimal bootstrap only: create the OpenTofu API user, ACL and token, then hand over. Kept tiny and idempotent. APT repos moved to OpenTofu (`host.tf`). |
| 3. Host config | OpenTofu `proxmox/tofu` (bpg provider, API) | APT repositories, DNS/time (`/etc/hosts` stays with the installer), `vmbr0`, storage (`local`, `local-zfs`), PCI/USB mappings, users/ACLs |
| 4. Guests | OpenTofu `proxmox/tofu` | HAOS VM 201, containers VM 200 (see the NixOS plan) |
| 5. Guest contents | HAOS backup restore; NixOS flake for VM 200 | Not part of the host |

Things the API cannot set stay as short manual steps in [recovery](recovery.md): BIOS/UEFI settings (VT-d, boot order, power-on after power loss).

## Captured host facts (needed for the rebuild)

From the docs and a read-only capture on 2026-11-27:

- Node `gmktecpve`, PVE 9.2.3, kernel `7.0.6-2-pve`, UEFI, systemd-boot on ext4 + LVM: switched from GRUB by hand after install with tweaks from the Proxmox forums (user-reported 2026-11-27; steps not recorded). The reinstall gets systemd-boot from the installer instead (ZFS root).
- Single NVMe `CT500T500SSD8` (500 GB). Current layout: ext4 root on LVM, `local` at `/var/lib/vz`, `local-lvm` thin pool `pve/data`.
- NICs: wired Intel I226-V (`igc`, `enp3s0`; the old host had it pinned as `nic0`) and Wi-Fi (`wlp1s0`, unused). Seen in the installer on 2026-11-27.
- Network: `vmbr0` on `nic0`, `<pve-address>/24`, gateway `<gateway>`. DNS server `<gateway>` (the router; verified 2026-11-27).
- iGPU mapping `iGPU`: now declared in [`proxmox/tofu/hardware_mappings.tf`](../proxmox/tofu/hardware_mappings.tf). No IOMMU cmdline or vfio overrides were present; PVE binds `vfio-pci` at VM start.
- HAOS USB: raw `usb0: host=1a86:55d4` (no USB mapping). Plan: declare a USB mapping and use it.
- Left-over `zfs_arc_max` in `/etc/modprobe.d/zfs.conf` despite the LVM layout: not carried forward.

## Decisions

| Topic | Decision |
|---|---|
| Filesystem / boot | **Single-disk ZFS (`raid0`), systemd-boot** (changed 2026-11-27, user: no GRUB). The installer uses systemd-boot via `proxmox-boot-tool` only for ZFS/Btrfs root on UEFI with Secure Boot off (user-confirmed off); ext4 + LVM always gets GRUB. ARC capped at 2 GiB (`zfs.arc-max`); guest disks are sparse zvols on `local-zfs`; no swap. Costs: more NVMe writes and RAM than LVM-thin. ZFS on one disk gives checksums and snapshots, not redundancy: recovery comes from the guest-level backups (HAOS, restic, Komodo dumps) and the declarative rebuild. |
| Install media | Answer file embedded in the ISO (`--fetch-from iso`); no answer server needed. `proxmox-auto-install-assistant` 9.2.5 from nixpkgs (in `devenv.nix`). |
| Network | Static address from the answer file (as before), not DHCP: the API endpoint, SSH and the provider all depend on it before any DNS exists. |
| Hostname | Node renamed `gmktecpve` → **`pve`**, FQDN `pve.<domain>`: a subdomain of a domain the user owns, kept in `homelab-secrets/network.json` (`domain`), not in this repo (user choice 2026-11-27). It allows split DNS and real Let's Encrypt certificates later. No DNS record exists yet: use the IP address until one does. The TLD is HSTS-preloaded, so browsers use HTTPS only for these names (plain-HTTP UIs such as HAOS `:8123` need the IP or a TLS proxy). |
| Secrets | Root password hash and OpenTofu API token in `homelab-secrets/proxmox.yaml` (SOPS). Injected with `sops exec-env … 'tofu apply'` as `TF_VAR_*`. The ISO is built locally and never committed. |
| OpenTofu state | Start fresh after reinstall. Archive the old `terraform.tfstate` outside Git, then delete. Drop the import blocks for the old host. |
| API access | Dedicated `tofu@pve` user + token `tofu@pve!tofu` (no privilege separation) with **Administrator on `/`**: managing users, ACLs, storage, network and APT needs `Permissions.Modify` and `Sys.Modify`, so a scoped role would not limit anything (changed 2026-11-27). `root@pam` only for the first-boot bootstrap and the provider's SSH upload path. |
| HAOS | VM 201 declared in OpenTofu (OVMF/Q35, EFI disk without Secure Boot keys, serial socket, USB mapping `haos-radio`), disk imported from the official HAOS qcow2 image (decompressed on the laptop and uploaded by OpenTofu: PVE's download-url cannot decompress `.xz`), then the latest backup restored in the HA onboarding UI. |
| VM backups | **No PBS** (user decision 2026-11-27: not on TrueNAS, skipped). Whole-VM backups are not needed for recovery: the host and VM 200 are rebuilt from this repo, HAOS from its own backups on TrueNAS, app data from restic, Komodo from its dumps. A small `vzdump` to a TrueNAS NFS share stays possible later (`TASKS.md` Stage 3). |
| Order vs. NixOS | Write the NixOS config (NixOS plan Phases 0–1) **before** wiping the host, so VM 200 comes back on NixOS directly. No interim Debian rebuild. |

## Repository changes

```text
proxmox/
├── install/
│   ├── answer.toml          # template: addresses and password hash substituted at build time
│   ├── build-iso.sh         # render, validate-answer, prepare-iso
│   ├── first-boot.sh        # tofu user/ACL/token bootstrap
│   └── README.md            # how to build the ISO and install
└── tofu/
    ├── host.tf              # apt repos, dns, hosts, time, vmbr0
    ├── storage.tf           # local, local-zfs
    ├── hardware_mappings.tf # iGPU (done), HAOS USB dongle
    ├── access.tf            # tofu user, role, ACLs
    ├── haos_vm.tf           # VM 201 + one-time image upload
    └── containers_vm.tf     # VM 200, NixOS (from the NixOS plan)
```

`proxmox-auto-install-assistant` and `mkpasswd` are in `devenv.nix` (2026-11-27); `sops` and `age` were already there.

## Phases

### Phase 0: Before wiping (old host still running)
- [x] Run the Ansible app-config backup to `/mnt/data/containers` (2026-11-27, run twice; 0 failures).
- [x] HAOS backup on TrueNAS (user-reported 2026-11-27).
- [x] Capture the iGPU mapping into OpenTofu (2026-11-27).
- [x] Komodo DB dump confirmed present (user-reported 2026-11-27).
- [x] TrueNAS snapshot skipped: user has all needed recovery files (2026-11-27).
- [x] Optional `vzdump` of VM 200/201 skipped by the user (2026-11-27).
- [x] Record BIOS settings in `docs/recovery.md` (2026-11-27).
- [x] Record the DNS server in `docs/recovery.md` (<gateway>, 2026-11-27).
- [x] Finish NixOS plan Phases 0–1 (public-repo prep, secrets repo, NixOS config), so VM 200 can be installed right after the host (2026-11-27; the optional `build-vm` test was skipped).

### Phase 1: Write the install and host definitions (repo only)
- [x] `answer.toml` + `first-boot.sh` + `build-iso.sh`; [ISO build instructions](../proxmox/install/README.md) (2026-11-27). The build script reads addresses from `homelab-secrets/network.json` and the hash from `proxmox.yaml`. `validate-answer` (9.2.5) passed on the template with placeholder values; a real ISO has not been built.
- [x] OpenTofu (2026-11-27): `host.tf`, `access.tf`, `storage.tf` (imports only for what the installer creates: `local`, `local-zfs`, `vmbr0`, plus `tofu@pve` from first-boot), USB mapping `haos-radio`, `haos_vm.tf` (was `vms.tf`). [README](../proxmox/tofu/README.md) rewritten with the post-reinstall order (host → HAOS → VM 200).
- [x] Remove import blocks (VM 201 import dropped; VM 200 imports were removed earlier). The Debian cloud-image and snippet resources stay: VM 200 still boots them once as the nixos-anywhere bootstrap (NixOS plan Phase 5 decides).
- [x] Add `proxmox.yaml` to `homelab-secrets` with `root_password_hash` (user, 2026-11-27; encrypted to the admin key). `TF_VAR_proxmox_api_token` is added after the install (Phase 2).
- [x] `tofu fmt -check`, `tofu validate` (2026-11-27, provider 0.121.0, no warnings).
- [x] Delete the old host's `proxmox/tofu/terraform.tfstate*` (2026-11-27, user decision: not archived; the old host is wiped). `truenas/tofu` state is untouched.
- [x] Optional dry run: install the ISO into a nested VM on the current PVE to test the answer file and first-boot script. Skipped: the real install (Phase 2) tested both.

### Phase 2: Reinstall (authorized downtime: HAOS and all apps offline)
- [x] Shut down guests; boot the prepared ISO; let the unattended install finish (2026-11-27, PVE 9.3-1, second attempt).
- [x] Verify SSH with the key and the web UI; confirm first-boot created the OpenTofu token; copy it into `proxmox.yaml` and delete `/root/tofu-token.json` (2026-11-27; old host keys removed from the laptop's `known_hosts`).
- [x] `tofu plan` with fresh state: expect only additions; review, then apply host config and the PCI/USB mappings (2026-11-27, user-run, `TF_VAR_proxmox_insecure=true`). First plan would have moved `vmbr0` to a nonexistent `nic0`: not applied, fixed to `enp3s0`. Apply: 4 imported, 8 added, 1 changed, then the ACL create failed (it exists); added an ACL import, second apply 1 imported. Host layer now matches the config.

### Phase 3: Restore guests
- [x] Apply HAOS VM 201 (2026-11-27: HAOS 18.4 image uploaded and VM created, 2 added; image removed afterwards, 1 destroyed); complete onboarding by restoring the latest backup from TrueNAS; verify the USB dongle and integrations.
  - Restored 2026-11-27 from the NAS backup (throwaway onboarding user, then network storage `homeassistant` and a restore of everything). Dongle passthrough works (`/dev/ttyACM0`, SONOFF Dongle Plus V2). Zigbee2MQTT found the dongle's network didn't match its config and re-formed it from `coordinator_backup.json`; afterwards every send failed (`Delivery failed`). Power-cycling a bulb made it rejoin and work. **On the next HAOS restore, expect this: power-cycle mains Zigbee devices; battery devices rejoin on wake or need a button press.**
- [x] Apply VM 200 and continue with NixOS plan Phase 3 (install, restore app data from `/mnt/data/containers`, Komodo, apps). NixOS Phase 3 done 2026-11-28.
  - 2026-11-28: apply created VM 200 (3 added), but its start hung: the host's `i915` had crashed in its probe at boot and still held the iGPU, so the `vfio-pci` rebind blocked in `driver_attach` (D state). Fix: `first-boot.sh` now blacklists `i915`/`xe` and binds `8086:46d4` to `vfio-pci`; run it by hand on this host, then reboot. Done 2026-11-28: VM 200 started and booted Debian after the reboot; untainted, plan clean.

### Phase 4: Verification
- [x] Test the recovery path once: HAOS restore (Phase 3, 2026-11-27), a restic restore of one app (NixOS plan Phase 4, 2026-11-28).
- [x] Update `docs/recovery.md` to the new flow: ISO → `tofu apply` → guest restores. Remove obsolete status notes (2026-11-28).

## Open questions

- Resolved 2026-11-27: no PBS (see Decisions); static address; `proxmox-auto-install-assistant` is in nixpkgs; `download_file` supports only gz/lzo/zst/bz2, so the HAOS image is pre-decompressed.

## To check after the reinstall

- APT resources: `host.tf` assumes PVE 9's deb822 files `/etc/apt/sources.list.d/pve-enterprise.sources` and `ceph.sources`, entry index 0.
- `proxmox_virtual_environment_file` with `content_type = "import"` for the HAOS upload (validated against the schema, not yet run).
- [x] `proxmox-boot-tool status` reports `uefi` (systemd-boot), kernel `7.0.14-30-pve`; `zfs_arc_max` is 2147483648 (2 GiB). Checked 2026-11-27.
- ~~The wired NIC is named `nic0`~~: wrong. The 9.3 install kept `enp3s0` (first host plan, 2026-11-27); `host.tf` now uses `enp3s0`.

## Install attempts

- 2026-11-27, 1st: aborted at network setup, `no filter defined` (a static `[network]` needs a NIC filter). Fixed with `filter.ID_NET_DRIVER = "igc"`. Nothing was written to the NVMe (the installer stops before partitioning).
- 2026-11-27, 2nd: succeeded. SSH as root with the laptop key works; `first-boot.sh` created the token.
- The first-boot hook output location; `first-boot.sh` assumes `pvesh`/`pveum` work at `ordering = "fully-up"`.
