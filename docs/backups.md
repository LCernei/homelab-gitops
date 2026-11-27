# Backup plan

## Recommended first pass

With limited storage, prioritize irreplaceable data and settings rather than making full VM images the only backup:

1. Keep media on TrueNAS. The current approved snapshot scope is only `data/containers` and `data/media/books`; both tasks are created according to local OpenTofu state; snapshot operation is user-confirmed (2026-11-13). These snapshots help recover from accidental deletion or unwanted changes, but they are on the same NAS and do not protect against NAS or pool failure.
2. Back up Home Assistant OS from Home Assistant itself to a separate TrueNAS dataset. In HA, add the `homeassistant` network share under **Settings → System → Storage**, then select it as a location for automatic backups. HA backups are encrypted by default; download the backup emergency kit and keep it somewhere other than the NAS. To limit size, choose only the data you need and exclude media/share folders if they are not needed for recovery. Restore onto a newly created HAOS VM, then restore the HA backup. HA's backup includes the selected HA configuration and app data; it does not recreate the PVE VM definition or USB passthrough. See [Home Assistant backup and restore](https://www.home-assistant.io/common-tasks/general/backups).
3. Back up the local app configuration directories beside the Compose files from the Debian VM to TrueNAS. Prioritize CWA's `containers/cwa/config`, Jellyfin's `containers/jellyfin/config`, qBittorrent's `containers/qbittorrent/config`, TREK's `containers/trek/state`, Komodo's `/home/debian/bootstrap/komodo/keys`, and Newt's secret configuration. Exclude Jellyfin cache and `containers/jellyfin/config/data/trickplay` previews by default; they are regenerable. CWA ingest now lives locally beside its Compose file and is intentionally excluded from backups. The books library and downloaded media remain on TrueNAS and should be covered by their snapshots or other recovery procedures.
4. Keep Compose files and recovery notes in Git. Debian VM 200 and the experimental template 9000 were destroyed on 2026-11-11. Recreate VM 200 from Debian Trixie's latest cloud image with OpenTofu/Cloud-Init, then configure it with Ansible; see [recovery](recovery.md). This avoids maintaining a separate template unless a customized golden image becomes useful.

In the target layout, Komodo's MongoDB data/config and Core/Periphery keys use explicit bind-mounted directories beside `/home/debian/bootstrap/komodo/compose.yaml` on the Debian VM's local disk. The user confirmed migration and app operation on 2026-11-14; the mirror has not yet been verified from the migrated layout. MongoDB was freshly initialized with user approval after checksum errors; this does not verify database recovery. The Komodo Compose definition writes database backups to local `/home/debian/bootstrap/komodo/backups/` (`./backups:/backups`); its init service prepares the directory before Core starts. The NAS mirror playbook now includes existing dumps at `/mnt/data/containers/komodo/backups/`, alongside optional Komodo keys and Dockge data from `/home/debian/bootstrap/dockge/data/`. It does not generate dumps; availability and recovery remain unverified. Verify those dated backups are present and included in recovery before relying on them. The mirror playbook now reads optional Komodo keys from `/home/debian/bootstrap/komodo/keys`; the NAS destination stays `/mnt/data/containers/komodo/keys`. Restore MongoDB from Komodo's scheduled database backup rather than copying its live data directory.

A periodic PVE VM backup is still useful for faster recovery, especially while the IaC and restore process are new. It is optional for the initial, storage-conscious setup. If added, keep a small number of recent backups and check their actual size before choosing retention. PVE VM backups do not replace Home Assistant backups or container app-data backups.

Keep Compose environment values in a git-ignored encrypted Ansible Vault file on the Ansible controller. Keep the Vault password in a separate password manager or secure location. Back up the encrypted file and password separately; the file cannot be recovered without its password. Ansible recreates the VM's ignored `.env` files from the vault. The user reports that Vault and its password are backed up in Bitwarden; per-service environment delivery has not been separately confirmed.

## Suggested TrueNAS dataset layout

The target local config source is `/home/debian/homelab-gitops/containers/<app>/config`; optional Komodo keys come from the separate bootstrap. Restore and verify those sources before running an exact mirror after migration. See the [layout guide](komodo-layout.md).

An on-demand first step is implemented in [`ansible/containers-backup.yml`](../ansible/containers-backup.yml); see the [manual backup instructions](../ansible/README.md#manual-app-state-backup). Standard rsync copies local configs directly to `/mnt/data/containers/<app>/config/` and optional bootstrap state to `/mnt/data/containers/komodo/keys/`, `/mnt/data/containers/komodo/backups/`, and `/mnt/data/containers/dockge/data/`. Running apps are stopped during each copy and restarted in cleanup. Existing matching NAS files are updated in place; destination-only and excluded files are deleted within the copied config/keys folders, leaving folders outside the explicitly listed scope untouched. There are no archives or dated copies. A failed run may leave a partial update, so rerun successfully before relying on it. The user reported a successful manual run on 2026-11-12 after fixing root-squashed mount access and layered automount detection. The user also reports that a manual app-config restore by copying files back works; the specific app and exact commands were not recorded. Inclusion of optional Komodo keys and availability of its database dumps were not separately confirmed. Dump generation, snapshots, and the planned restricted backup dataset below remain separate; the existing container-data export has broader access.

Keep the current media datasets and make backup data separate so access and retention can be managed independently:

```text
data/
├── media/
│   ├── books/
│   ├── documents/
│   └── movies/
└── backups/
    ├── homeassistant/
    ├── containers/
    └── proxmox/          # optional; create if full VM backups are enabled
```

Export only the needed child datasets over NFS. The user explicitly chose an unrestricted host/network allow-list for the HAOS backup share; any client that can reach TrueNAS NFS can read and write that share. The planned `containers` share (restic repository for VM 200, `truenas/tofu/containers_backup.tf`, applied 2026-11-27, not yet used) is restricted to the containers VM address and maps all clients to `homelab`. Access rules for other future backup shares remain undecided. Do not let containers mount the backup datasets. Keep backup retention bounded so a backup loop cannot fill the pool. For a minimal setup, create `homeassistant` and `containers` first; add `proxmox` after measuring the VM backup size.

The approved snapshot tasks are defined in `truenas/tofu/snapshots.tf`: `data/containers` daily at 03:00 with 14-day retention, and `data/media/books` every Sunday at 03:15 with 30-day retention, in `Europe/Chisinau`. Local state confirms both tasks exist (books ID 1, containers ID 2); recovery imports are retained. Snapshot operation is user-confirmed (2026-11-13); no other snapshot tasks are requested. Both include ordinary subfolders but exclude child datasets. Empty/unchanged snapshots are allowed so scheduled recovery points are retained. TrueNAS expires snapshots during scheduled task processing, so a weekly task can retain a snapshot beyond 30 days until its next cleanup run. Snapshots are space-efficient when files remain unchanged, but deleting or rewriting large files can consume extra space. A snapshot on this NAS is not a second copy. A separate USB disk or off-site copy is needed to protect against loss of the TrueNAS host or pool.

## HAOS network backup target

[`homeassistant.tf`](../truenas/tofu/homeassistant.tf) now defines `data/backups` and `data/backups/homeassistant`, non-recursive root-owned permissions (`0:0`, mode `770`) on the child dataset, and its read/write NFS share. No dedicated user or group is created. HAOS backup setup and a successful backup to TrueNAS were confirmed by the user on 2026-11-13. All four resources are present in local OpenTofu state; recovery import blocks now include the NFS share ID 10. The emergency kit is stored in Bitwarden (user-confirmed 2026-11-13). HAOS runs automatic weekly backups with three retained copies, plus occasional manual backups (user-confirmed 2026-11-13). HAOS recovery is accepted without a restore test (user decision 2026-11-13); the task is closed and no restore was performed.

Like the existing containers share, this uses a dataset, explicit Unix permissions, and a simple read/write export. HAOS Supervisor writes backups as root, so this export sets Maproot User/Group to `root` and uses root-owned permissions; a direct copy of the containers share's `1000:1000` ownership would not give root-squashed HAOS writes access. No account or password is needed. Host and network allow-lists are empty by user choice. Any reachable client using UID 0 can read/write this backup dataset through the share. No other share's permissions or identity mappings are changed. Compression is LZ4; quotas, snapshots, backup schedule, and retention are not configured by this change.

For future changes, generate and review a fresh plan. The resources already exist; do not recreate them. If state is lost, use the retained import blocks and the state-recovery guide. From the repository root, with the usual TrueNAS API credentials available, generate a plan:

```sh
tofu -chdir=truenas/tofu plan -out=homeassistant-backups.tfplan
```

With the current configuration and intact state, expect **no changes**; this has not been checked against the live NAS in this documentation update. Stop if existing datasets, shares, or permissions would change unexpectedly. Review the exact saved plan before applying it; the saved plan is sensitive and ignored by Git. The existing NFS service must remain available; this change does not modify its global settings or restart it explicitly.

Old creation plans are obsolete; never reuse them for subsequent changes.

The configured HAOS connection can be recreated at the user-reported address `<haos-address>`:

1. Open **Settings → System → Storage → Add storage**.
2. Enter name `homeassistant`, usage **Backup**, type **Network File System (NFS)**, server `<nas-address>`, and remote share path `/mnt/data/backups/homeassistant`.
3. Select **Connect**. NFS needs no username/password here; the share permits the Supervisor's root identity.
4. Open **Settings → System → Backups → Configure backup settings**. Select this location for automatic backups. The configured policy is weekly backups with three retained copies, plus occasional manual backups (user-confirmed 2026-11-13). Confirm the default location for action/CLI backups too; the first storage added with Backup usage normally becomes the default.
5. Download the backup emergency kit and keep it outside the NAS, for example in Bitwarden. Create a manual backup to the NAS, confirm completion and location, then test recovery separately. The successful backup was user-confirmed and the redundant YAML inventory has been removed; storage details now live in `docs/inventory.md`.

HAOS has built-in network storage management through Supervisor; **no custom fstab entry, Ansible automount, or Debian mount is needed**. Registering the storage in HAOS is the mount configuration. Creating the share alone does not configure HAOS or create a backup.

Official references: [HAOS network storage](https://www.home-assistant.io/common-tasks/os/#network-storage), [Supervisor mount management](https://contributors.home-assistant.io/apps/supervisor-api/host/#mounts), and [Home Assistant backups](https://www.home-assistant.io/common-tasks/general/backups/).

## Restore checklist

- **HAOS:** create a fresh HAOS VM with the documented PVE hardware settings, boot it, and restore the latest HA backup from the onboarding restore flow or the backup page. Retrieve the encryption emergency key from its separate safe location. Recheck USB passthrough after restore.
- **Containers VM:** recreate Debian and Docker Engine; restore app-state directories; verify NFS mounts; deploy the selected Compose stack. Avoid restoring cache.
- **Media:** recover files from a ZFS snapshot for accidental changes. A separate copy is required if the NAS or its pool is lost.

The user reported the manual container backup playbook completed successfully on 2026-11-12. A manual app-config restore was also reported successful. HAOS backup setup and a successful backup on TrueNAS were user-confirmed on 2026-11-13. The emergency kit is stored in Bitwarden (user-confirmed). Weekly automatic backups with three retained copies and occasional manual backups are user-confirmed. HAOS recovery is accepted without restore testing (user decision 2026-11-13). Snapshots and Komodo database recovery verification remain outstanding.

## OpenTofu state recovery

The `.tf` configuration files are tracked in Git; the local state files are deliberately ignored and are not backed up by a Git push:

- `proxmox/tofu/terraform.tfstate`
- `truenas/tofu/terraform.tfstate`

State records the association between resource definitions and existing Proxmox/TrueNAS objects, along with resource attributes. The user chooses to recover lost state by re-importing live resources rather than keep external state backups. Preserve normal local state and keep it private; loss of state does not delete the running infrastructure. Follow the [complete re-import procedure](opentofu-state-recovery.md) before any apply after state loss. Import requires surviving remote objects, credentials, and verified identifiers, and cannot reconstruct all creation-time metadata or recover lost application data. The adjacent `.tfstate.backup` files remain local previous-state copies. The full recovery workflow has not yet been tested.

## Alert delivery

Telegram test alert delivery was confirmed by the user on 2026-11-13. The fresh export confirms Telegram target ID 3, enabled at NOTICE severity; it is now declared in OpenTofu with an import block and private attributes. The user confirmed an import-only apply (1 imported, zero remote changes) on 2026-11-13, and local state confirms ID 3. The later plan proposed recreating E-Mail and SNMP Trap, so those obsolete definitions/imports have been retired. Any residual state entries are forgotten without remote deletion; the working Telegram target remains untouched.
