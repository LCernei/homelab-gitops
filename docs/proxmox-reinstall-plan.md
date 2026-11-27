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
| 2. First boot | `[first-boot]` hook script in the ISO (`proxmox/install/first-boot.sh`) | Minimal bootstrap only: switch to no-subscription repos, create the OpenTofu API user/role and token, then hand over. Kept tiny and idempotent. |
| 3. Host config | OpenTofu `proxmox/tofu` (bpg provider, API) | APT repositories, DNS/hosts/time, `vmbr0`, storage (`local`, `local-lvm`, NFS/PBS), PCI/USB mappings, users/roles/ACLs, backup jobs |
| 4. Guests | OpenTofu `proxmox/tofu` | HAOS VM 201, containers VM 200 (see the NixOS plan) |
| 5. Guest contents | HAOS backup restore; NixOS flake for VM 200 | Not part of the host |

Things the API cannot set stay as short manual steps in [recovery](recovery.md): BIOS/UEFI settings (VT-d, boot order, power-on after power loss).

## Captured host facts (needed for the rebuild)

From the docs and a read-only capture on 2026-11-27:

- Node `gmktecpve`, PVE 9.2.3, kernel `7.0.6-2-pve`, systemd-boot (UEFI).
- Single NVMe `CT500T500SSD8` (500 GB). Current layout: ext4 root on LVM, `local` at `/var/lib/vz`, `local-lvm` thin pool `pve/data`.
- Network: `vmbr0` on `nic0`, `<pve-address>/24`, gateway `<gateway>`. DNS server `<gateway>` (the router; verified 2026-11-27).
- iGPU mapping `iGPU`: now declared in [`proxmox/tofu/hardware_mappings.tf`](../proxmox/tofu/hardware_mappings.tf). No IOMMU cmdline or vfio overrides were present; PVE binds `vfio-pci` at VM start.
- HAOS USB: raw `usb0: host=1a86:55d4` (no USB mapping). Plan: declare a USB mapping and use it.
- Left-over `zfs_arc_max` in `/etc/modprobe.d/zfs.conf` despite the LVM layout: not carried forward.

## Decisions

| Topic | Decision |
|---|---|
| Filesystem | **ext4 + LVM-thin** (same as today). ZFS on a single disk adds RAM pressure on a 16 GB host for little gain; VM safety comes from PBS. |
| Install media | Answer file embedded in the ISO (`--fetch-from iso`); no answer server needed |
| Secrets | Root password hash, OpenTofu bootstrap/API token, PBS credentials in `homelab-secrets/proxmox.yaml` (SOPS). Injected with `sops exec-env … 'tofu apply'` as `TF_VAR_*`. The ISO is built locally and never committed. |
| OpenTofu state | Start fresh after reinstall. Archive the old `terraform.tfstate` outside Git, then delete. Drop the import blocks for the old host. |
| API access | Dedicated `tofu@pve` user + token with a scoped role. `root@pam` only for the first-boot bootstrap and the provider's SSH upload path. |
| HAOS | VM 201 declared in OpenTofu (OVMF/Q35, EFI disk, serial socket, USB mapping), disk imported from the official HAOS qcow2 image, then the latest backup restored in the HA onboarding UI. |
| PBS | Recommended: PBS as a VM/app on **TrueNAS**, so VM backups survive a PVE host loss. PVE gets it as `proxmox_storage_pbs` plus a nightly `backup_job`. (Resolves the open PBS question in the NixOS plan.) |
| Order vs. NixOS | Write the NixOS config (NixOS plan Phases 0–1) **before** wiping the host, so VM 200 comes back on NixOS directly. No interim Debian rebuild. |

## Repository changes

```text
proxmox/
├── install/
│   ├── answer.toml          # no secrets: password hash is substituted at ISO build time
│   ├── first-boot.sh        # repos + tofu user/token bootstrap
│   └── README.md            # how to build the ISO (proxmox-auto-install-assistant)
└── tofu/
    ├── host.tf              # apt repos, dns, hosts, time, vmbr0
    ├── storage.tf           # local, local-lvm, pbs (+ nfs if needed)
    ├── hardware_mappings.tf # iGPU (done), HAOS USB dongle
    ├── access.tf            # tofu user, role, ACLs
    ├── backups.tf           # PBS backup job(s)
    ├── haos_vm.tf           # VM 201
    └── containers_vm.tf     # VM 200, NixOS (from the NixOS plan)
```

Add `proxmox-auto-install-assistant` (or run it via `nix shell`/the PVE ISO's own tooling: verify availability in nixpkgs), `sops` and `age` to `devenv.nix`.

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
- [ ] Finish NixOS plan Phases 0–1 (public-repo prep, secrets repo, NixOS config), so VM 200 can be installed right after the host.

### Phase 1: Write the install and host definitions (repo only)
- [ ] `answer.toml` + `first-boot.sh`; ISO build instructions; validate with `proxmox-auto-install-assistant validate-answer`. Take the host address, gateway and DNS from `homelab-secrets/network.json`; don't commit them in plaintext.
- [ ] OpenTofu: `host.tf`, `access.tf`, `storage.tf` (rewrite without imports), USB mapping, `backups.tf`, `haos_vm.tf`.
- [ ] Remove import blocks and the Debian cloud-init resources that the NixOS plan replaces.
- [ ] Add `proxmox.yaml` (root password hash, API token, PBS credentials) to `homelab-secrets`.
- [ ] `tofu fmt -check`, `tofu validate`.
- [ ] Optional dry run: install the ISO into a nested VM on the current PVE to test the answer file and first-boot script.

### Phase 2: Reinstall (authorized downtime: HAOS and all apps offline)
- [ ] Shut down guests; boot the prepared ISO; let the unattended install finish.
- [ ] Verify SSH with the key and the web UI; confirm first-boot created the OpenTofu token.
- [ ] `tofu plan` with fresh state: expect only additions; review, then apply host config and the PCI/USB mappings.

### Phase 3: Restore guests
- [ ] Apply HAOS VM 201; complete onboarding by restoring the latest backup from TrueNAS; verify the USB dongle and integrations.
- [ ] Apply VM 200 and continue with NixOS plan Phase 3 (install, restore app data from `/mnt/data/containers`, Komodo, apps).

### Phase 4: Backups and verification
- [ ] PBS on TrueNAS, PVE storage + nightly job; test a file-level and a full-VM restore.
- [ ] Update `docs/recovery.md` to the new flow: ISO → `tofu apply` → guest restores. Remove obsolete status notes.

## Open questions

- PBS placement: TrueNAS (recommended) or a VM on PVE with an NFS datastore?
- Should the answer file use DHCP with a router reservation instead of a static address?
- Is `proxmox-auto-install-assistant` available in nixpkgs, or must the ISO be prepared on PVE / in a Debian container?
- HAOS image: confirm the bpg `download_file` resource can decompress the official `.qcow2.xz` image, or pre-decompress it.
