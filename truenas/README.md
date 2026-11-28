# TrueNAS recovery and configuration

TrueNAS SCALE 25.10.8 (configuration export from 2026-11-13). Datasets, NFS shares, snapshot tasks and selected system settings are declared in [`tofu/`](tofu/README.md). The [inventory](../docs/inventory.md#truenas-datasets-and-exports) lists the datasets, their consumers and their protection; [backups](../docs/backups.md) covers what is backed up to the NAS.

## Config export

Follow the [export checklist](../docs/truenas-config-export.md) to capture the system configuration, ZFS properties, pool and device inventory, and dataset root owners and ACLs, then copy them off the NAS.

After TrueNAS configuration changes, download a system configuration export from **System → Advanced Settings → Manage Configuration → Download File**. Select **Export Password Secret Seed** so encrypted settings can be restored on a replacement boot device. The export contains sensitive settings: encrypt it before storing a copy outside Git and outside the NAS, and keep its password outside both (Bitwarden can hold the password, but Bitwarden Free has no file attachments). If the pool is ever encrypted, keep its recovery key separately too.

The export restores TrueNAS settings, not the files in the pool. The 2026-11-13 export was inspected read-only; protected storage for it outside the NAS is not confirmed yet (`TASKS.md`, Stage 2).

## Configuration as code

OpenTofu with the official `truenas/truenas` provider manages the datasets, permissions, NFS shares and snapshot tasks, plus the accounts, services, system settings, maintenance tasks and alert target adopted from the export ([coverage review](../docs/truenas-tofu-coverage.md)). Everything was adopted import-only. Lost state is rebuilt by [re-import](../docs/opentofu-state-recovery.md), tested in isolation on 2026-11-28.

Consumers:

- **Containers VM 200** (NixOS) mounts the three media shares and its restic repository `data/backups/containers`. Only that restic share has an allow-list (`<containers-address>`).
- **HAOS** writes its backups to `data/backups/homeassistant` through Supervisor network storage.

The media and HAOS shares have empty host and network allow-lists: any client that can reach the NAS can request them. Unix modes limit file access (`1000:1000` `775` on media, `0:0` `770` on the HAOS share with root mapped). Restrict the exports if that access model changes.

The old `data/containers` dataset (the Debian VM's config mirror) and its NFS share were deleted on 2026-11-28.
