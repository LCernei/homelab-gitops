# TrueNAS configuration coverage

Use the [export checklist](truenas-config-export.md) to repeat the configuration and storage-metadata captures used for this review.

The user-provided TrueNAS 25.10.8 configuration export was inspected read-only on 2026-11-13. The export and its password secret seed remain outside Git. The user also supplied `zfs get -r all data` output and pool status on 2026-11-13. A numeric `getfacl` inventory for the two user dataset roots was also supplied. These are point-in-time inventories, not a current remote health check. The raw ZFS and ACL inventories are stored in the Git-ignored `truenas/inventory-exports/` directory.

## Declared configuration

| Files in `truenas/tofu/` | Coverage |
|---|---|
| `media.tf`, `homeassistant.tf`, `containers_backup.tf` | Datasets, non-recursive root permissions, and NFS exports. Media shares explicitly preserve the exported Mapall user/group `homelab`. Share IDs 5, 6, 7 and 10 match the export; share 11 (`data/backups/containers`) was created after it (2026-11-27). `containers.tf` (`data/containers`, share 9) was deleted on 2026-11-28. |
| `datasets.tf` | Imports the existing `data` root dataset and `data/users`, `data/users/lc`; preserves root LZ4 compression, access-time and ACL-type/mode settings. Non-recursive user dataset root permissions preserve `0:0`/`755` on `/mnt/data/users` and `3001:3001`/`774` on `/mnt/data/users/lc`. Internal `.system` datasets remain server-managed. |
| `accounts.tf` | Existing `truenas_admin`, `lc`, and `homelab` accounts and primary groups. Preserves UIDs/GIDs, homes, shells, password-enabled/disabled flags, SMB flags, sudo settings, and supplementary administrator membership. Built-in accounts and privileges remain server-managed. |
| `services.tf` | NFS and SSH settings plus all eight exported service boot flags. Only NFS and SSH are enabled at boot. Current running state is not in the database and is left unmanaged. |
| `system.tf` | Hostname/domain, configured gateway/DNS overrides, service discovery, management UI settings, timezone, selected advanced settings, system dataset pool, resilver schedule, and global 2FA settings. |
| `maintenance.tf` | Three existing Debian-pool NTP servers and the existing `data` pool scrub task: Sunday midnight, with a 35-day threshold. Pool lookup uses its name; OpenTofu does not create or restructure the pool. |
| `alerts.tf` | Imports the existing Telegram target (ID 3, name `telegram`, enabled, NOTICE severity) from the fresh 2026-11-13 export. Retires obsolete E-Mail/SNMP Trap addresses without remote deletion (`destroy = false`). Telegram delivery is user-confirmed; its import-only apply is user-confirmed (1 imported, zero remote changes) and local state confirms ID 3. |

The additions have retained import blocks and `prevent_destroy`. On 2026-11-13, the user reported a successful apply: **33 imported, 0 added, 0 changed, 0 destroyed**. This adopted existing configuration without remote modifications. Later changes still require a fresh reviewed plan.

## Private inputs

The Telegram attributes from the fresh 2026-11-13 export are stored as `TF_VAR_truenas_alert_attributes` in `homelab-secrets/truenas.yaml` (SOPS; moved from the local `truenas/tofu/export.auto.tfvars.json` on 2026-11-28). The sensitive `truenas_alert_attributes` input is keyed by `telegram` and contains its type, bot token, and chat IDs. Old E-Mail/SNMP Trap attributes have been replaced. `sops exec-env` supplies it together with the API key. Do not print or commit it, and do not recreate a local `*.auto.tfvars.json` with it: such files override the environment. API credentials are supplied separately. Sensitive attributes can still be stored in local state and saved plans; protect both.

Passwords, password hashes, API keys, private keys, certificates, and the secret seed were not copied into tracked configuration. Account imports preserve existing credentials; these definitions cannot recreate user passwords or authorized SSH keys on a blank NAS. Keep the protected configuration export for complete system recovery. OpenTofu state and saved plans remain sensitive even when attributes are marked sensitive.

## Findings preserved for separate decisions

- The export recorded `America/Los_Angeles`, but the later user-provided live plan shows `Europe/Chisinau` (2026-11-13). The definition now preserves `Europe/Chisinau`; no timezone change is intended. Scrub schedules use the NAS timezone.
- The export permitted weak SSH cipher options `AES128-CBC` and `NONE`. At the user's request, OpenTofu now sets `weak_ciphers = []`; local state now confirms `weak_ciphers = []`, while SSH access after hardening is user-confirmed (2026-11-13). Password authentication remains disabled.
- Global 2FA is disabled and the web UI does not redirect HTTP to HTTPS. These settings were preserved, not endorsed or changed.
- Mail has no SMTP server configured in the export. The user subsequently confirmed Telegram test alerts work (2026-11-13); the fresh export confirms target ID 3 and NOTICE severity, now declared with a retained import and private inputs; the user confirmed the import-only apply, and local state confirms ID 3. The later plan proposed recreating E-Mail and SNMP Trap; their definitions/imports are now retired so that will not happen. A removed block forgets any surviving state entries without deleting remote objects.
- There were no periodic snapshot tasks in the export. The user has now approved only two new tasks in `snapshots.tf`: containers daily at 03:00 / 14 days, books Sunday at 03:15 / 30 days, NAS timezone `Europe/Chisinau`. Local state now confirms both tasks exist, books ID 1 and containers ID 2; recovery imports are retained. Snapshot operation is user-confirmed (2026-11-13); manual versus scheduled execution was not specified.

## Dataset inventory and remaining limits

The supplied ZFS output confirms all ten non-internal filesystems: `data`, `data/backups`, `data/backups/homeassistant`, `data/containers`, `data/media` and its three children, `data/users`, and `data/users/lc`. All are unencrypted, have no quotas or reservations, and use POSIX ACL type. (Since then `data/backups/containers` was added, 2026-11-27, and `data/containers` deleted, 2026-11-28.) Root LZ4 compression, `atime=off`, and `aclmode=discard` are inherited by children. The media parent locally sets `recordsize=1M` and hidden snapshot directories; its children inherit these. Explicit `copies=1` settings on media datasets and `data/users` are preserved. No child overrides are added for inherited properties.

The provider does not expose the observed `xattr=on` or `aclinherit=discard` dataset properties; these remain documented rather than managed. Create-only encryption settings, default properties, and volatile statistics are not pinned merely to mirror every line of `zfs get all`.

The supplied pool status reports a two-disk mirror, ONLINE, and a 2026-11-08 scrub with zero repaired bytes and no errors. It is not sufficient for safe pool recreation: full disk identifiers, pool properties, and an explicit disk-layout review are still needed. The existing pool is looked up, never created or restructured by these additions.

Neither the settings database nor `zfs get` contains actual filesystem ownership, mode bits, or ACL entries. The separate numeric `getfacl` inventory confirms only basic owner/group/other entries and no default ACL on the two user dataset roots. These are represented as non-recursive permission resources: `/mnt/data/users` is `0:0`, mode `755`; `/mnt/data/users/lc` is `3001:3001`, mode `774`. Mode `774` grants others directory read but no traversal; it is preserved as observed. No extended ACL resource or recursive operation is needed. Existing media/container permissions still rely on earlier observations; permissions throughout directory trees have not been inventoried. Private keys and other secret-bearing configuration remain covered by the protected export rather than Git.

Unused service defaults, built-in ACL templates/privileges, internal reporting/catalog metadata, disk identifiers, and cloud-enrollment metadata are intentionally not adopted as application configuration. This is expanded coverage of the configured NAS, not a complete replacement for a TrueNAS configuration restore.

## Review and adopt

With API credentials available:

```sh
tofu -chdir=truenas/tofu plan -out=adopt-config.tfplan
```

Review the complete saved plan before applying. The completed adoption was import-only. Local state now tracks both snapshot tasks, the Telegram target, and hardened SSH settings. With no further drift or configuration changes, the next plan should show no changes; this has not been checked against the live NAS by the agent. No other remote changes are intended. Do not approve service restarts, account changes, UI changes, system-dataset migration, pool operations, or replacements as incidental adoption. Singleton resources can change settings in place despite `prevent_destroy`.

Static formatting and validation passed. The user subsequently completed the import-only apply with 33 imports and zero remote changes (2026-11-13). No service restart or restore was performed by the agent.
