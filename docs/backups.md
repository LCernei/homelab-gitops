# Backups

What is backed up, where, and how to restore it. Everything lands on TrueNAS; there is no copy outside the NAS yet (open decision in `TASKS.md`). Recovery order and full rebuild steps are in [recovery](recovery.md).

| What | How | Where | Schedule and retention | Restore tested |
|---|---|---|---|---|
| Containers VM app data (`/srv/appdata`) | restic (`nixos/modules/backups.nix`) | `data/backups/containers`, repository `restic/` | Daily 03:30 (± 15 min); keep 7 daily, 5 weekly, 12 monthly | Yes, one app's config (2026-11-28) |
| Komodo database | Komodo's scheduled dump into `/srv/appdata/komodo/backups`, then restic | Same as above | Komodo's backup schedule and rotation; then restic retention | Yes, into the live MongoDB (2026-11-28) |
| Driving theory progress (SQLite) | The app's daily `VACUUM INTO` copy at `/srv/appdata/driving/backup/app.db`, then restic | Same as above | Daily copy (one kept); then restic retention | No |
| Home Assistant OS | HAOS automatic backups | `data/backups/homeassistant` | Weekly, 3 copies, plus occasional manual backups | Yes, restored onto the recreated VM 201 (2026-11-27, user-reported) |
| Books | ZFS snapshots | `data/media/books` | Sunday 03:15, kept 30 days | Snapshot operation confirmed (2026-11-13), no file restore recorded |
| Containers VM OS, Proxmox host, VM hardware | Not backed up: rebuilt from this repository | Git | | Host reinstall and VM 200 install done 2026-11-27/28 |
| Secrets | `homelab-secrets` (private Git, sops + age); admin age key and HAOS emergency kit in Bitwarden | GitHub, Bitwarden | On change | Decryption used for every deploy |

Not backed up: movies and documents (no snapshots), Jellyfin cache and Trickplay images, CWA ingest (transient), OpenTofu state (recovered by [re-import](opentofu-state-recovery.md)), and Pangolin's host (see [Pangolin notes](pangolin.md)). Snapshots on the same pool do not protect against loss of the NAS or the pool.

## Containers VM: restic

`services.restic.backups.appdata` backs up `/srv/appdata` to the NFS share `<nas-address>:/mnt/data/backups/containers`, automounted at `/mnt/backups/containers`. The password is `restic/RESTIC_PASSWORD` in `homelab-secrets/containers.yaml`; without it, and the admin age key that decrypts it, the repository is unreadable. The unit has `RequiresMountsFor` on `/srv` and the repository mount, so it never backs up from, or initializes a repository onto, a bare local directory.

Excluded:

- `/srv/appdata/jellyfin/cache` and `/srv/appdata/jellyfin/config/data/trickplay`: regenerable.
- `/srv/appdata/cwa/ingest`: transient; CWA imports and removes files.
- `/srv/appdata/komodo/mongo`: live MongoDB files are not crash-consistent. The dumps in `/srv/appdata/komodo/backups` are backed up instead.
- `/srv/appdata/driving/app.db*`: the live SQLite database and its WAL files. The app's daily copy in `/srv/appdata/driving/backup/` is backed up instead; to restore, stop the stack and copy it back to `app.db`.

The share is restricted to `<containers-address>` and maps all clients to `homelab` (1000:1000), because restic runs as root on the VM and the NAS squashes root. The dataset is `1000:1000` mode `770`, defined with `prevent_destroy` in `truenas/tofu/containers_backup.tf` (NFS share ID 11).

First run (2026-11-28): snapshot `fede66e4`, 286 files, 43 MiB (33 MiB stored), 4 s.

### Commands

As root on the VM. `restic-appdata` is the NixOS wrapper with the repository and password set.

```sh
systemctl start restic-backups-appdata      # manual run (same as the timer)
journalctl -u restic-backups-appdata -n 40 --no-pager
restic-appdata snapshots
restic-appdata restore latest --include /srv/appdata/<app> --target /root/restore-test
diff -r /root/restore-test/srv/appdata/<app> /srv/appdata/<app>
```

For a real restore of one app, stop its Stack in Komodo first, then restore with `--target /`. For a whole VM, see [recovery](recovery.md#restore-app-data-from-restic).

### Komodo database

Komodo writes one dated folder per dump into `/srv/appdata/komodo/backups` (one `.gz` per collection), and restic picks it up. Restore a dump into the live database with Core stopped: [commands](nixos-containers-plan.md#komodo-database-restore). Core and Periphery keys in `/srv/appdata/komodo/keys` are app state too; if they are lost, both generate a new matching pair on first start.

The dumps from the old Debian VM were deleted with `data/containers` on 2026-11-28; current dumps are only in `/srv/appdata/komodo/backups` and restic.

## Home Assistant OS

HAOS backs itself up to TrueNAS through Supervisor network storage; no mount on any other host is involved. Backups are encrypted; the emergency kit with the key is in Bitwarden.

`truenas/tofu/homeassistant.tf` defines `data/backups`, `data/backups/homeassistant` (`0:0`, mode `770`) and its NFS share (ID 10). The share maps root to `root` because Supervisor writes as root, and has no host or network allow-list (user choice): any client that can reach TrueNAS NFS as UID 0 can read and write it.

Connect it in HAOS:

1. **Settings → System → Storage → Add network storage**: name `homeassistant`, usage **Backup**, type NFS, server `<nas-address>`, remote path `/mnt/data/backups/homeassistant`.
2. **Settings → System → Backups → Backup settings**: select `homeassistant` for automatic backups; weekly, keep 3. Check the default location for manual backups too.

References: [Home Assistant backups](https://www.home-assistant.io/common-tasks/general/backups/), [HAOS network storage](https://www.home-assistant.io/common-tasks/os/#network-storage).

## Snapshots

Defined in `truenas/tofu/snapshots.tf` (`Europe/Chisinau`): `data/media/books` on Sunday at 03:15 for 30 days (task ID 1). It includes ordinary folders, not child datasets, and is taken even when nothing changed. The `data/containers` task (ID 2) was deleted with that dataset on 2026-11-28. TrueNAS expires them during scheduled processing, so a weekly snapshot can outlive 30 days until the next cleanup. Deleting or rewriting large files after a snapshot costs extra space.

## Open items

Tracked in `TASKS.md`: measure backup sizes and pool capacity over time; decide whether the media datasets need snapshots or another copy; decide on a second copy outside the NAS and the house.

## Alerts

TrueNAS sends alerts to Telegram (target ID 3, NOTICE severity, declared in OpenTofu with private attributes from `homelab-secrets`). Test delivery worked on 2026-11-13. The containers VM has no backup failure alerting yet: check `journalctl -u restic-backups-appdata` after changes.
