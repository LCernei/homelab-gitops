# Homelab recovery and GitOps tasks

This list reflects the state last inspected. “Configured” means a change was made; it does not mean it has passed a recovery test. See [the inventory](docs/inventory.md) for current architecture and source-of-truth boundaries.

## Completed setup

- [x] Add selected Compose definitions to `containers/`.
- [x] Remove the retired Grimmory stack from the Debian VM and repository; queue its waiting EPUB in CWA ingest.
- [x] Configure Docker to require the TrueNAS movies, books, and documents NFS mounts before startup.
- [x] Record the inspected PVE layout and rebuild sequence in `docs/recovery.md`.
- [x] Document a storage-conscious backup plan, including HAOS-specific restore steps, in `docs/backups.md`.
- [x] Record observed TrueNAS version, datasets, and NFS shares under `truenas/`.
- [x] Add import-first OpenTofu/Terraform definitions for existing TrueNAS media datasets and NFS shares.
- [x] Add repository guidance and a current-state inventory for people and automation.
- [x] Record observed Proxmox and TrueNAS hardware in `docs/hardware.md`.
- [x] Document the planned DNS, reverse-proxy, identity, TrueCommand, and GitOps architecture.
- [x] Add import-first OpenTofu definitions for the existing Proxmox guests (historical: VM 200 and template were later decommissioned).

## Stage 1: Verify the existing storage guard

- [x] After rebuilding Debian VM 200, confirm all four NAS automounts (movies, books, documents, app-data) work over NFSv4.2.
- [x] During that window, validate the container service mount dependency with a planned Docker service restart; confirm expected behavior and check logs. Superseded by the NixOS VM (2026-11-28): the mount guard was tested on NixOS ([procedure](docs/nixos-containers-plan.md#testing-the-mount-guard)).
- [x] Update `docs/recovery.md` with the observed result and any required repair steps ([mount guard](docs/recovery.md#mount-guard), 2026-11-28).
- [x] Record the TrueNAS DIMM manufacturer and part number from the privileged SMBIOS query in `docs/hardware.md`.

## Stage 2: Decide backup scope and NAS access

These decisions are prerequisites for creating backup targets and defining them in IaC.

- [x] Choose manual mirror scope: CWA, Jellyfin, and qBittorrent config plus optional Komodo keys; exclude CWA ingest and regenerable Jellyfin cache/Trickplay. Recover Newt environment values from separately backed-up Vault; verify Komodo database dumps separately.
- [ ] Decide whether media snapshots are sufficient for the books and downloaded media, or whether any data needs a separate backup copy.
- [x] Choose no NFS host/network restrictions for the HAOS backup share; record HAOS address `<haos-address>` (user-reported).
- [x] Confirm stable client IPs and access rules for future Debian/PVE backup shares. Superseded by the NixOS VM (2026-11-28): the restic share is restricted to `<containers-address>`; no PVE backup share (no PBS).
- [x] Choose initial snapshot retention: containers daily / 14 days, books weekly / 30 days; no other snapshot datasets for now (user decision 2026-11-13). Monitor actual space use.
- [x] Download a TrueNAS configuration export with its password secret seed (25.10.8 export provided and inspected 2026-11-13).
- [ ] Confirm encrypted storage for that export outside Git and outside the NAS; keep the archive password in Bitwarden if using password encryption.

## Stage 3: Configure and verify backups

After Stage 2 decisions are recorded in `docs/backups.md`:

- [x] Define HAOS backup datasets, root-owned permissions, and an unrestricted NFS share with root mapping; no dedicated account. Created resources are present in local OpenTofu state.
- [x] Create the HAOS backup target and verify a completed backup on TrueNAS (user-reported 2026-11-13); record recovery imports from local state, including NFS share ID 10.
- [x] Create a separate container backup dataset/share if still wanted; add `proxmox` only if a measured VM backup justifies it. `data/backups/containers` created 2026-11-27 (restic); no `proxmox` dataset.
- [x] Complete HAOS backup setup with a successful backup on TrueNAS (user-reported 2026-11-13).
- [x] Store the HAOS backup emergency kit in Bitwarden (user-confirmed 2026-11-13).
- [x] Configure weekly automatic HAOS backups with three retained copies, plus occasional manual backups (user-confirmed 2026-11-13).
- [x] After confirming a successful HAOS backup, consolidate the YAML storage inventory into `docs/inventory.md`, update references, and delete the redundant YAML inventory.
- [x] Configure and run manual config mirrors to the existing NAS app folders (user-reported success 2026-11-12); exclude CWA ingest and regenerable caches.
- [x] Implement the on-demand rsync mirror playbook and fix NFS mount verification for root squashing and layered automounts; user reported a successful run on 2026-11-12.
- [x] Include optional Komodo keys/existing database dumps and Dockge data from `/home/debian/bootstrap` in the NAS mirror; copy both manager definitions with the bootstrap playbook.
- [x] Verify the expanded bootstrap backup run, dated Komodo database dumps, and database recovery. Superseded by the NixOS VM (2026-11-28): restic replaced the mirror; a Komodo dump was restored into the live database.
- [x] Back up Ansible Vault and its password in Bitwarden (user-reported).
- [x] Define requested snapshots only: containers daily at 03:00 / 14 days; books Sunday at 03:15 / 30 days, NAS timezone Europe/Chisinau. Creation is recorded in local state.
- [x] Create the two snapshot tasks; local state confirms books ID 1 and containers ID 2. Retain recovery import blocks.
- [x] Verify snapshot operation (user-confirmed 2026-11-13; manual versus scheduled execution not specified).
- [x] Confirm Telegram alert delivery works (user-reported 2026-11-13).
- [x] Retire obsolete E-Mail/SNMP Trap definitions and imports so they are not recreated. Forget residual state entries without remote deletion.
- [x] Read the fresh export and declare existing Telegram target ID 3, enabled at NOTICE severity, with a recovery import and private attributes.
- [x] Import Telegram target ID 3 without remote changes (user-reported 2026-11-13: 1 imported, 0 added, 0 changed, 0 destroyed); local state confirms adoption.
- [ ] Measure initial backup sizes and verify pool capacity and retention behavior.
- [x] Test a manual app-config restore by copying the saved files back; user reports it works. The specific app and exact commands were not recorded.
- [x] Accept HAOS backup recovery without a restore test (user decision 2026-11-13); task closed, restore not performed.
- [ ] Decide whether to retain a small number of PVE VM backups after measuring size; keep them supplemental to HAOS and app-data backups.
- [ ] Decide whether irreplaceable NAS data needs a second copy outside the NAS/house.

## Stage 4: Adopt infrastructure into IaC

- [x] Create a scoped TrueNAS API key outside Git and review an import-only OpenTofu plan for the existing media datasets and NFS shares.
- [x] Import the four existing media datasets and three NFS shares; the reviewed apply reported 7 imported, 0 added, 0 changed, 0 destroyed.
- [x] Choose state-loss recovery by re-importing existing live resources instead of external state backups; document all current resource addresses and import identifiers in `docs/opentofu-state-recovery.md`.
- [x] Add import blocks for all nineteen current resources, grouped above desired state in each resource file; record containers NFS share ID 9 from local state.
- [x] Verify all five NFS share IDs against the provided 25.10.8 export (2026-11-13); retain recovery import blocks.
- [x] Test the documented TrueNAS re-import workflow in an isolated recovery exercise (2026-11-28, [result](docs/opentofu-state-recovery.md#truenas-exercise-2026-11-28)).
- [x] Declare and create the protected TrueNAS app-data dataset as a separate OpenTofu resource after reviewing a one-addition plan.
- [x] Inspect the TrueNAS media dataset root owners, modes, and ACLs over read-only SSH; declare matching non-recursive permissions resources in OpenTofu.
- [x] Review and apply the four media dataset permission resources; confirm the plan does not recursively change dataset contents. All four are in local state and the 2026-11-28 plan shows no changes.
- [x] Declare UID/GID 1000 and mode `770` for the app-data dataset mountpoint using the TrueNAS filesystem-permissions resource.
- [x] Review and apply the permissions plan.
- [x] Verify the effective app-data dataset owner/group/mode on TrueNAS after the successful OpenTofu apply (`1000:1000`, `770`).
- [x] Create the read/write app-data NFS share with empty host/network allow-lists (user-reported apply success; reachable to any client that can access TrueNAS).
- [x] Manually mount the app-data export on Debian and verify that UID 1000 can write.
- [x] Configure and verify the persistent app-data automount on Debian; `findmnt` reports NFSv4.2.
- [x] Confirm the updated `docker.service` `RequiresMountsFor` drop-in is installed and loaded for the NAS app-data mount.
- [x] Copy the original service-data directory to the NAS app-data export and compare contents with `diff -qr`; no content differences were reported at that time.
- [x] Update the NAS-side Compose copies with explicit app-data paths and leave Jellyfin cache local.
- [x] Update tracked Compose copies to use NAS paths for persistent app data and keep Jellyfin cache local.
- [x] Decommission VM 200 and experimental template 9000; preserve HAOS VM 201 (user-reported apply: 0 added, 0 changed, 2 destroyed).
- [x] Draft OpenTofu/Cloud-Init VM creation and the repeatable Ansible container-host playbook.
- [x] Review the VM 200 plan; it showed three additions and no changes or destructions, with no provider deprecation warnings.
- [x] Attempt the VM 200 apply; the Cloud-Init snippet upload failed because `local` did not allow `snippets` and `/var/lib/vz/snippets` was absent. VM creation was not confirmed.
- [x] Run a fresh user-controlled OpenTofu plan and apply for the LAN-filtered guest IP output; the user reported `<containers-address>`.
- [x] Apply the reviewed storage and VM creation plan; user reported `1 imported, 2 added, 1 changed, 0 destroyed`.
- [x] Confirm the guest IP output returns the Debian VM's LAN address rather than `127.0.0.1` before running Ansible.
- [x] Confirm from the PVE UI that VM 200 is running and reports `<containers-address>`.
- [x] Check guest RAM; Debian reports 5.5 GiB available and no swap.
- [x] Confirm the pinned `ansible.posix` collection is available (user-reported installation).
- [x] Run Ansible once; NFS entries and the Docker Apt repository were configured, then the playbook stopped because the service drop-in directory did not exist.
- [x] Rerun the corrected Ansible playbook; user reports it completed successfully.
- [x] Verify app-data ownership and mode (`1000:1000`, `770`) on the new VM.
- [x] Diagnose why `/dev/dri` is absent: Intel PCI device `8086:46d4` is visible in the guest, but the running cloud kernel has no `i915` module.
- [x] Add Debian's standard `linux-image-amd64` kernel to the Ansible host configuration as the repeatable fix for the missing cloud-kernel module.
- [x] Boot Debian VM 200 into the standard kernel; verify `i915` loads and `/dev/dri` contains card and render devices.
- [x] After restoring Jellyfin, verify the container can access `/dev/dri/card1` and `/dev/dri/renderD128` and confirm hardware transcoding works. Superseded by the NixOS VM (2026-11-28): hardware transcoding works; the Compose file maps all of `/dev/dri`.
- [x] Confirm the local CWA, Jellyfin, and qBittorrent configs contain the intended migrated settings and verify each app. Superseded by the NixOS VM (2026-11-28): configs restored by checksum and all apps checked in NixOS Phase 3.
- [ ] Add approved backup datasets, NFS access lists, and snapshot schedules to TrueNAS IaC after Stage 2 decisions are complete.
- [x] Create the Proxmox API user and token outside Git; keep the token secret out of this repository.
- [x] Initialize `proxmox/tofu/` and confirm `tofu validate` succeeds.
- [x] Reconcile VM 200's existing PCI ROM and startup settings in HCL; review the follow-up plan and confirm its only updates are provider-only guest-agent IP lookup settings.
- [x] Apply the reviewed Proxmox plan to import VMs 200/201 and template 9000; no Proxmox VM configuration changes were in the reviewed diff.
- [x] Run a fresh Proxmox `tofu plan`; it reported no changes.
- [x] Test Proxmox state reconstruction in isolation, including bootstrap file metadata and VM disk creation inputs; review the resulting plan for unexpected replacements. Keep normal local state out of Git. Done 2026-11-28 ([result](docs/opentofu-state-recovery.md#proxmox-exercise-2026-11-28)): the bootstrap files would have been replaced; fixed with `ignore_changes`, now 16 imports and four provider-only updates.
- [x] Extend PVE IaC to approved host/network/storage settings without changing the current VM disks or the iGPU/USB mappings unintentionally. Host, network and storage were already in `host.tf`/`storage.tf` (plan clean 2026-11-28); added datacenter options (import-only, `keyboard` unchanged) and the Telegram notification target and matcher through `proxmox/scripts/notifications.sh`, because the provider has no notification resources. Firewall stays unmanaged (user decision 2026-11-28).
- [x] Apply the datacenter-options import (2026-11-29: 1 imported, 0 changed; follow-up plan clean) and run `notifications.sh apply` and `test` (target `telegram` and matcher `telegram-alerts` created); the test message arrived in Telegram (user-confirmed 2026-11-29).
- [x] Record PVE `rpool` topology and properties in `docs/hardware.md` (2026-11-28; serials omitted).
- [x] Inspect VM 9000's generated Cloud-Init user-data; no `cicustom` snippet reference was found, and the non-secret defaults are recorded in `docs/recovery.md`.
- [x] Configure the Debian 13 GenericCloud URL to follow Trixie's rolling `latest` image; do not recreate the experimental template unless it proves useful.
- [x] Inspect the TrueNAS 25.10.8 export and declare 28 additional existing objects with imports: local accounts/groups, NFS/SSH and service boot flags, system settings, NTP/scrub, and alert targets. Preserve media Mapall mappings. No remote apply performed.
- [x] Adopt the additional TrueNAS definitions through an import-only apply (user-reported 2026-11-13): 33 imported, 0 added, 0 changed, 0 destroyed. Keep notification attributes private and recoverable outside the checkout.
- [x] Reconcile timezone with the later live plan: preserve `Europe/Chisinau`, superseding the older export value.
- [x] Prepare requested SSH hardening in OpenTofu: disable AES128-CBC/NONE with `weak_ciphers = []`; authentication settings unchanged.
- [x] Apply SSH hardening; local state confirms `weak_ciphers = []` (2026-11-13).
- [x] Verify SSH access after hardening (user-confirmed 2026-11-13).
- [x] Inspect supplied ZFS dataset properties and mirror status (2026-11-13); declare all ten non-internal filesystems, preserve explicit properties and inheritance, and prepare three additional dataset imports (31 new imports total).
- [x] Inspect the supplied user dataset ACL inventory and declare matching non-recursive root permissions: users `0:0`/`755`, lc home `3001:3001`/`774`, basic POSIX entries only. Two permission imports included in the user-reported 33-import apply; no remote changes.
- [ ] Capture full TrueNAS `data` pool disk identifiers and pool properties before considering pool recreation ([procedure](docs/truenas-config-export.md#2-capture-zfs-properties-and-pool-layout); raw IDs go to homelab-secrets); current definitions adopt the existing pool only. Deferred 2026-11-28.

## Stage 5: Add naming, routing, and management services

- [ ] Decide whether the router can provide DNS overrides; if not, plan Technitium with a fallback resolver that remains available during container-host outages.
- [ ] Deploy Technitium and add stable local DNS records for the PVE host, TrueNAS, the containers VM, HAOS, and selected services.
- [ ] Choose and deploy a local reverse proxy for HTTPS host routing; keep PVE/TrueNAS admin endpoints LAN-only and validate service clients before restricting direct ports.
- [x] Start Komodo Core/MongoDB/Periphery with Vault-backed credentials (user-reported); prepare the new standalone bootstrap/shared-checkout layout separately.
- [ ] Add TrueCommand as a non-critical management dashboard after backups are configured; back up its persistent data and keep TrueNAS-native alerts enabled.
- [ ] Decide between Pocket ID (OIDC/passkeys) and a broader IdP such as Authentik if SAML/LDAP are required; test backup and break-glass access before connecting important services.

## Stage 6: Move service deployment toward GitOps

- [x] Separate manager sources into `bootstrap/komodo` and `bootstrap/dockge`; update Ansible source paths, app discovery, runtime-data ignores, and setup/recovery documentation. VM runtime paths are unchanged.

- [x] Choose a standalone Komodo bootstrap at `/home/debian/bootstrap/komodo` and one linked shared Repo at `/home/debian/homelab-gitops`; prepare Ansible bootstrap, app secrets, and backup source paths.
- [x] Complete the standalone Komodo bootstrap/shared Repo migration and deploy linked app Stacks; user confirms all apps work (2026-11-14). MongoDB was reinitialized with user approval because no Komodo data needed preserving; this was not a database restore.
- [x] Run and verify the NAS config mirror from the migrated layout; verify optional Komodo keys and database dumps separately. Superseded by the NixOS VM (2026-11-28): the mirror is retired; restic and the Komodo dump restore were tested.
- [x] Retain Dockge's Compose reference definition for now; no live service changes were made.
- [x] Before changing managed storage, confirm local state is present and complete; if lost, follow `docs/opentofu-state-recovery.md` before any apply. Checked 2026-11-28 before retiring `data/containers`: plan clean against local state.
- [x] Confirm the local OpenTofu state tracks `data/containers`, its UID/GID 1000 permissions, and its NFS share; review a user-run plan for unexpected changes. Moot: `data/containers` was deleted on 2026-11-28.
- [x] Verify the `data/containers` export is mounted on Debian at `/mnt/data/containers`, with the expected owner and mode.
- [x] Move the five app-data directories to the new export; a read-only comparison found them only in the destination, and no containers were running.
- [x] Unmount the empty legacy export from Debian and remove its obsolete fstab entry; verify the new export and container-host mount dependencies remain active.
- [x] Remove the empty legacy dataset and NFS share through the user-run TrueNAS OpenTofu apply; read-only check confirmed the dataset is absent.
- [x] Verify the new paths and data before restoring Compose services. Superseded by the NixOS VM (2026-11-28): app data is under `/srv/appdata`.
- [x] Deploy app Stacks from the shared Komodo-managed `containers/` checkout; user confirms all apps work (2026-11-14). Hardware transcoding and post-migration backups remain separate checks.
- [x] Point CWA, Jellyfin, qBittorrent, and Komodo local state mounts at ignored directories beside their Compose files; one-shot Compose init services prepare app-owned paths, and Mongo initializes its database directory ownership.
- [x] Add dynamic Ansible Vault delivery for Compose folders with `.env.example` files; the user reports Vault and its password are backed up in Bitwarden; per-service secret delivery has not been separately confirmed.
- [x] Split Ansible host management and Compose app configuration into separate playbooks; the app playbook prepares secrets but does not deploy stacks.
- [x] Set the next Proxmox VM build name and Cloud-Init hostname to `containers`; the user will recreate the VM and run OpenTofu.
- [x] Rename the OpenTofu VM resource to `containers` with a `moved` block, then remove VM 200's destroy guard so its explicitly planned replacement can proceed after the user reviews the plan.
- [ ] Add future services (for example Pocket ID) with documented dependencies, persistent-data paths, secrets, and backup requirements.

## Stage 7: Rebuild the containers VM on NixOS

Planned (2026-11-27). Full design, decisions, and phase checklists: [NixOS containers plan](docs/nixos-containers-plan.md). It supersedes the Ansible/Debian items above for VM 200 once Phase 3 is done. Scope: Komodo stays; CWA, Jellyfin, qBittorrent, Newt migrate; TREK and Dockge are dropped; secrets move to a private `homelab-secrets` repo (sops-nix).

- [x] Phase 0: prepare for a public repository.
- [x] Phase 1: write the NixOS configuration (repo only, 2026-11-27; the optional local VM test was skipped).
- [x] Phase 2: OpenTofu changes for the data disk and backup dataset (TrueNAS applied 2026-11-27, Proxmox 2026-11-28).
- [x] Phase 3: migrate VM 200 (authorized downtime; done 2026-11-28, mount guard tested).
- [x] Phase 4: restic backups and Komodo dump checks, with restore tests (no PBS, user decision 2026-11-27). Done 2026-11-28: restic enabled, app-config and live Komodo DB restores tested.
- [x] Decide the fix for Komodo Periphery losing the Docker socket after a `docker.socket` restart (stale file bind with `live-restore`): a `komodo-periphery-reconnect` unit restarts Periphery when its socket inode is stale (user decision 2026-11-28; see the plan's mount guard section).
- [x] Deploy `komodo-periphery-reconnect` and test it (2026-11-28, user-run): after `systemctl restart docker.socket` it found the stale inode and restarted only `komodo-periphery`; app uptimes unchanged, no connection errors.
- [x] Phase 5: clean up Ansible/Dockge/TREK, rewrite docs, publish (2026-11-28; repository public, Komodo clones re-pointed).

## Stage 8: Reinstall Proxmox VE declaratively

Planned (2026-11-27). Full design and phase checklists: [Proxmox reinstall plan](docs/proxmox-reinstall-plan.md). Runs with Stage 7: finish the NixOS config before wiping the host. Pre-wipe backups (Ansible app configs, HAOS) and the iGPU mapping capture are done.

- [x] Phase 0: pre-wipe backups and records; NixOS Phases 0–1 done (2026-11-27).
- [x] Phase 1: answer file, first-boot script, OpenTofu host/guest definitions (repo only, 2026-11-27; ZFS root with systemd-boot).
- [x] Phase 2: reinstall PVE (authorized downtime; done 2026-11-27, PVE 9.3).
- [x] Phase 3: restore HAOS and VM 200 (HAOS 2026-11-27, VM 200 2026-11-28).
- [x] Phase 4: restore tests; rewrite recovery docs (2026-11-28: HAOS restore 2026-11-27, restic app restore and recovery docs 2026-11-28).
