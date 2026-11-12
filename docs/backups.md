# Backup plan

## Recommended first pass

With limited storage, prioritize irreplaceable data and settings rather than making full VM images the only backup:

1. Keep the media on TrueNAS and enable ZFS snapshots for the existing `data/media` datasets. These snapshots help recover from accidental deletion or unwanted changes, but they are on the same NAS and do not protect against NAS or pool failure.
2. Back up Home Assistant OS from Home Assistant itself to a separate TrueNAS dataset. In HA, add the `homeassistant` network share under **Settings → System → Storage**, then select it as a location for automatic backups. HA backups are encrypted by default; download the backup emergency kit and keep it somewhere other than the NAS. To limit size, choose only the data you need and exclude media/share folders if they are not needed for recovery. Restore onto a newly created HAOS VM, then restore the HA backup. HA's backup includes the selected HA configuration and app data; it does not recreate the PVE VM definition or USB passthrough. See [Home Assistant backup and restore](https://www.home-assistant.io/common-tasks/general/backups).
3. Back up the local app configuration directories beside the Compose files from the Debian VM to TrueNAS. Prioritize CWA's `containers/cwa/config`, Jellyfin's `containers/jellyfin/config`, qBittorrent's `containers/qbittorrent/config`, Komodo's `containers/komodo/keys`, and Newt's secret configuration. Exclude Jellyfin cache and `containers/jellyfin/config/data/trickplay` previews by default; they are regenerable. CWA ingest now lives locally beside its Compose file and is intentionally excluded from backups. The books library and downloaded media remain on TrueNAS and should be covered by their snapshots or other recovery procedures.
4. Keep Compose files and recovery notes in Git. Debian VM 200 and the experimental template 9000 were destroyed on 2026-11-11. Recreate VM 200 from Debian Trixie's latest cloud image with OpenTofu/Cloud-Init, then configure it with Ansible; see [recovery](recovery.md). This avoids maintaining a separate template unless a customized golden image becomes useful.

Komodo's MongoDB data/config and Core/Periphery keys use explicit bind-mounted directories beside its Compose file on the Debian VM's local disk. The Komodo Compose definition sends scheduled database backups to `/mnt/data/containers/komodo/backups`; verify those dated backups are present and included in recovery before relying on them. Include `containers/komodo/keys` in app-state backups. Restore MongoDB from Komodo's scheduled database backup rather than copying its live data directory.

A periodic PVE VM backup is still useful for faster recovery, especially while the IaC and restore process are new. It is optional for the initial, storage-conscious setup. If added, keep a small number of recent backups and check their actual size before choosing retention. PVE VM backups do not replace Home Assistant backups or container app-data backups.

Keep Compose environment values in a git-ignored encrypted Ansible Vault file on the Ansible controller. Keep the Vault password in a separate password manager or secure location. Back up the encrypted file and password separately; the file cannot be recovered without its password. Ansible recreates the VM's ignored `.env` files from the vault. The user reports that Vault and its password are backed up in Bitwarden; per-service environment delivery has not been separately confirmed.

## Suggested TrueNAS dataset layout

An on-demand first step is implemented in [`ansible/containers-backup.yml`](../ansible/containers-backup.yml); see the [manual backup instructions](../ansible/README.md#manual-app-state-backup). Standard rsync copies local configs directly to `/mnt/data/containers/<app>/config/` and optional Komodo keys to `/mnt/data/containers/komodo/keys/`. Running apps are stopped during each copy and restarted in cleanup. Existing matching NAS files are updated in place; destination-only and excluded files are deleted within the copied config/keys folders, leaving sibling ingest and database-backup folders untouched. There are no archives or dated copies. A failed run may leave a partial update, so rerun successfully before relying on it. The user reported a successful manual run on 2026-11-12 after fixing root-squashed mount access and layered automount detection. The user also reports that a manual app-config restore by copying files back works; the specific app and exact commands were not recorded. Inclusion of optional Komodo keys and availability of its database dumps were not separately confirmed. Database dumps, snapshots, and the planned restricted backup dataset below remain separate; the existing container-data export has broader access.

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

Export only the needed child datasets over NFS and restrict each export to its intended client. Do not let containers mount the backup datasets. Keep backup retention bounded so a backup loop cannot fill the pool. For a minimal setup, create `homeassistant` and `containers` first; add `proxmox` after measuring the VM backup size.

Use a ZFS snapshot schedule for `data/media` and short retention for the backup datasets. Snapshots are space-efficient when files remain unchanged, but deleting or rewriting large files can consume extra space. A snapshot on this NAS is not a second copy. A separate USB disk or off-site copy is needed to protect against loss of the TrueNAS host or pool.

## Restore checklist

- **HAOS:** create a fresh HAOS VM with the documented PVE hardware settings, boot it, and restore the latest HA backup from the onboarding restore flow or the backup page. Retrieve the encryption emergency key from its separate safe location. Recheck USB passthrough after restore.
- **Containers VM:** recreate Debian and Docker Engine; restore app-state directories; verify NFS mounts; deploy the selected Compose stack. Avoid restoring cache.
- **Media:** recover files from a ZFS snapshot for accidental changes. A separate copy is required if the NAS or its pool is lost.

The user reported the manual container backup playbook completed successfully on 2026-11-12. A manual app-config restore was also reported successful. Dedicated backup datasets, schedules, snapshots, retention, HAOS restore testing, and Komodo database recovery verification remain outstanding.

## OpenTofu state recovery

The `.tf` configuration files are tracked in Git; the local state files are deliberately ignored and are not backed up by a Git push:

- `proxmox/tofu/terraform.tfstate`
- `truenas/tofu/terraform.tfstate`

State records the association between resource definitions and existing Proxmox/TrueNAS objects, along with resource attributes. The user chooses to recover lost state by re-importing live resources rather than keep external state backups. Preserve normal local state and keep it private; loss of state does not delete the running infrastructure. Follow the [complete re-import procedure](opentofu-state-recovery.md) before any apply after state loss. Import requires surviving remote objects, credentials, and verified identifiers, and cannot reconstruct all creation-time metadata or recover lost application data. The adjacent `.tfstate.backup` files remain local previous-state copies. The full recovery workflow has not yet been tested.
