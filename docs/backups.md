# Backup plan

## Recommended first pass

With limited storage, prioritize irreplaceable data and settings rather than making full VM images the only backup:

1. Keep the media on TrueNAS and enable ZFS snapshots for the existing `data/media` datasets. These snapshots help recover from accidental deletion or unwanted changes, but they are on the same NAS and do not protect against NAS or pool failure.
2. Back up Home Assistant OS from Home Assistant itself to a separate TrueNAS dataset. In HA, add the `homeassistant` network share under **Settings → System → Storage**, then select it as a location for automatic backups. HA backups are encrypted by default; download the backup emergency kit and keep it somewhere other than the NAS. To limit size, choose only the data you need and exclude media/share folders if they are not needed for recovery. Restore onto a newly created HAOS VM, then restore the HA backup. HA's backup includes the selected HA configuration and app data; it does not recreate the PVE VM definition or USB passthrough. See [Home Assistant backup and restore](https://www.home-assistant.io/common-tasks/general/backups).
3. Back up the smaller container app-state directories from the Debian VM to TrueNAS. Prioritize Calibre-Web Automated configuration, Jellyfin configuration, qBittorrent configuration, and Newt's secret configuration. Exclude Jellyfin cache and Trickplay previews by default; they are regenerable. The books library and downloaded media are on the TrueNAS media datasets and should be covered by their snapshots.
4. Keep Compose files and recovery notes in Git. Debian VM 200 and the experimental template 9000 were destroyed on 2026-11-11. Recreate VM 200 from Debian Trixie's latest cloud image with OpenTofu/Cloud-Init, then configure it with Ansible; see [recovery](recovery.md). This avoids maintaining a separate template unless a customized golden image becomes useful.

A periodic PVE VM backup is still useful for faster recovery, especially while the IaC and restore process are new. It is optional for the initial, storage-conscious setup. If added, keep a small number of recent backups and check their actual size before choosing retention. PVE VM backups do not replace Home Assistant backups or container app-data backups.

Keep Compose environment values in a git-ignored encrypted Ansible Vault file on the Ansible controller. Keep the Vault password in a separate password manager or secure location. Back up the encrypted file and password separately; the file cannot be recovered without its password. Ansible recreates the VM's ignored `.env` files from the vault. The actual Vault file and password have not yet been provisioned.

## Suggested TrueNAS dataset layout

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

No backup target, schedule, or restore test has been configured yet.
