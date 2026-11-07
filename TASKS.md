# Homelab recovery and GitOps tasks

This list reflects the state last inspected. “Configured” means a change was made; it does not mean it has passed a recovery test. See [the inventory](docs/inventory.md) for current architecture and source-of-truth boundaries.

## Completed setup

- [x] Add selected Docker Compose definitions to `stacks/` while leaving Dockge and its live stack files in place.
- [x] Remove the retired Grimmory stack from the Docker VM and repository; queue its waiting EPUB in CWA ingest.
- [x] Configure Docker to require the TrueNAS movies, books, and documents NFS mounts before startup.
- [x] Record the inspected PVE layout and rebuild sequence in `docs/recovery.md`.
- [x] Document a storage-conscious backup plan, including HAOS-specific restore steps, in `docs/backups.md`.
- [x] Record observed TrueNAS version, datasets, and NFS shares under `truenas/`.
- [x] Add import-first OpenTofu/Terraform definitions for existing TrueNAS media datasets and NFS shares.
- [x] Add repository guidance and a current-state inventory for people and automation.
- [x] Record observed Proxmox and TrueNAS hardware in `docs/hardware.md`.
- [x] Document the planned DNS, reverse-proxy, identity, TrueCommand, and GitOps architecture.
- [x] Add import-first OpenTofu definitions for the existing Proxmox VMs and Debian template.

## Stage 1: Verify the existing storage guard

- [ ] During a planned maintenance window, confirm the Debian VM's books and documents automounts work.
- [ ] During that window, validate the Docker startup dependency with a planned Docker restart; confirm expected service behavior and check logs.
- [ ] Update `docs/recovery.md` with the observed result and any required repair steps.
- [x] Record the TrueNAS DIMM manufacturer and part number from the privileged SMBIOS query in `docs/hardware.md`.

## Stage 2: Decide backup scope and NAS access

These decisions are prerequisites for creating backup targets and defining them in IaC.

- [ ] Confirm which Docker app-state paths are required for recovery, including CWA config/ingest, Jellyfin config, qBittorrent config, Newt secrets, and Dockge state.
- [ ] Decide whether media snapshots are sufficient for the books and downloaded media, or whether any data needs a separate backup copy.
- [ ] Confirm stable client IPs and access rules for HAOS, the Debian VM, and PVE before creating restricted NFS backup shares.
- [ ] Choose snapshot and backup retention limits that fit the NAS's available capacity.
- [ ] Confirm a valid GPG public key and that its matching private key can be kept safely offline before exporting TrueNAS config with the password secret seed. The currently published key was rejected as invalid; no export has been created.

## Stage 3: Configure and verify backups

After Stage 2 decisions are recorded in `docs/backups.md`:

- [ ] Create separate TrueNAS backup datasets and restricted NFS shares for HAOS and Docker app data; add `proxmox` only if a measured VM backup justifies it.
- [ ] Configure automatic HAOS backups to the TrueNAS target and keep the emergency kit outside the NAS.
- [ ] Configure backups for required Docker app-state directories; exclude regenerable caches.
- [ ] Configure ZFS snapshot schedules and bounded retention for media and backup datasets.
- [ ] Measure initial backup sizes and verify pool capacity and retention behavior.
- [ ] Test restoring at least one Compose app and one HAOS backup; record the exact steps and result.
- [ ] Decide whether to retain a small number of PVE VM backups after measuring size; keep them supplemental to HAOS and app-data backups.
- [ ] Decide whether irreplaceable NAS data needs a second copy outside the NAS/house.

## Stage 4: Adopt infrastructure into IaC

- [ ] Create a scoped TrueNAS API key outside Git and review an import-only OpenTofu plan for the existing media datasets and NFS shares.
- [ ] Import existing TrueNAS resources only after confirming the plan has no unexpected remote changes; securely back up the resulting state.
- [ ] Add approved backup datasets, NFS access lists, and snapshot schedules to TrueNAS IaC after Stage 2 decisions are complete.
- [x] Create the Proxmox API user and token outside Git; keep the token secret out of this repository.
- [x] Initialize `proxmox/tofu/` and confirm `tofu validate` succeeds.
- [x] Reconcile the Docker VM's existing PCI ROM and startup settings in HCL; review the follow-up plan and confirm its only updates are provider-only guest-agent IP lookup settings.
- [x] Apply the reviewed Proxmox plan to import VMs 200/201 and template 9000; no Proxmox VM configuration changes were in the reviewed diff.
- [x] Run a fresh Proxmox `tofu plan`; it reported no changes.
- [ ] Make a secure backup of `proxmox/tofu/terraform.tfstate` outside this checkout; keep the state file and any copies out of Git.
- [ ] Extend PVE IaC to approved host/network/storage settings without changing the current VM disks or the iGPU/USB mappings unintentionally.
- [x] Inspect VM 9000's generated Cloud-Init user-data; no `cicustom` snippet reference was found, and the non-secret defaults are recorded in `docs/recovery.md`.
- [ ] Capture the Debian base image URL/name, release/build, SHA-256, format/architecture, and template creation steps; add a reproducible template build definition so VM 9000 can be recreated after loss of PVE local storage.
- [ ] Encrypt a TrueNAS configuration export to the confirmed recipient key and store only the encrypted export in GitHub. Keep the private key and any pool recovery key separately.

## Stage 5: Add naming, routing, and management services

- [ ] Decide whether the router can provide DNS overrides; if not, plan Technitium with a fallback resolver that remains available during Docker VM outages.
- [ ] Deploy Technitium and add stable local DNS records for the PVE host, TrueNAS, Docker VM, HAOS, and selected services.
- [ ] Choose and deploy a local reverse proxy for HTTPS host routing; keep PVE/TrueNAS admin endpoints LAN-only and validate service clients before restricting direct ports.
- [ ] Add TrueCommand as a non-critical management dashboard after backups are configured; back up its persistent data and keep TrueNAS-native alerts enabled.
- [ ] Decide between Pocket ID (OIDC/passkeys) and a broader IdP such as Authentik if SAML/LDAP are required; test backup and break-glass access before connecting important services.

## Stage 6: Move service deployment toward GitOps

- [ ] Choose a CI/CD or GitOps deployment path for the Debian VM and document how secrets reach services without entering Git.
- [ ] Keep Dockge in place until the replacement path is tested and recovery steps are documented.
- [ ] Migrate the live stacks from `/home/debian/docker` to the selected Git-driven workflow in a planned change; verify mounts and app data before and after.
- [ ] Add future services (for example Pocket ID) with documented dependencies, persistent-data paths, secrets, and backup requirements.
