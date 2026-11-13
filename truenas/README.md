# TrueNAS recovery and configuration

The latest user-provided configuration export is from TrueNAS SCALE 25.10.8 (2026-11-13); the earlier live inspection recorded 25.10.4. This directory records the observed storage layout and the intended recovery configuration. The consolidated [inventory](../docs/inventory.md) records observed storage and backup status.

## Config export

Follow the [complete export checklist](../docs/truenas-config-export.md) to capture the system configuration, ZFS properties, pool/device inventory, and dataset root owners/ACLs, then copy them off the NAS.

After TrueNAS configuration changes, download a system configuration export from **System → Advanced Settings → Manage Configuration → Download File**. Select **Export Password Secret Seed** so encrypted settings can be restored on a replacement boot device. This export includes sensitive settings; protect it with encryption before storing an independent backup outside Git. Store the decryption key outside both the repository and the NAS. If the pool uses encryption, preserve its recovery key separately as well.

The export restores TrueNAS settings. It does not back up files in the pool. Keep data protection tasks and independent data copies in place.

## GitHub and config export

Keep TrueNAS configuration exports and their encryption passwords outside Git. Bitwarden Free can hold an archive password, but does not support file attachments; an encrypted archive can be stored independently of the NAS.

A configuration export with its password secret seed was provided and inspected read-only on 2026-11-13. Protected backup storage is not yet confirmed. A GPG recipient is unnecessary if using a password-encrypted archive instead.

## IaC direction

Use versioned, readable definitions for the intended datasets, NFS exports, access lists, and snapshot schedules. The official `truenas/truenas` provider supports TrueNAS SCALE 25.10. Four existing media datasets and three NFS shares were imported into local OpenTofu state without remote changes. Container app data now lives in `data/containers`, with UID/GID 1000, mode 770, and a read/write NFS share. The data move is complete; a read-only comparison showed the five service directories only in the destination. The user reports applying the OpenTofu cleanup for the former empty dataset and share; a read-only check confirmed the dataset no longer exists. The old guest mount has been removed. The current share has no host/network allowlist. Manual config mirrors and an app-config restore have worked (user-reported). HAOS backup setup and a successful backup to `data/backups/homeassistant` are user-confirmed (2026-11-13); HAOS recovery is accepted without restore testing (user decision 2026-11-13). Add backup datasets and snapshot tasks only after their access and retention are decided.

The media, containers, and HAOS NFS shares have empty host and network allow-lists, which permits any client that can reach the NAS to request them. The containers app-data export is read/write. Unix mode `770` limits file access to UID/GID 1000, but the export itself is reachable by any client that can reach TrueNAS. Restrict exports to intended clients if this access model changes.

## Export-based OpenTofu coverage

The [coverage review](../docs/truenas-tofu-coverage.md) lists the additional system, account, service, maintenance, and notification definitions derived from the 25.10.8 export, plus the settings that still require a protected export or live inventory. The user reported completing the import-only apply on 2026-11-13: 33 imported, 0 added, 0 changed, 0 destroyed.
