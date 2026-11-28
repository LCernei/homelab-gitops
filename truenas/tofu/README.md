# TrueNAS OpenTofu

Declares datasets, permissions, NFS shares, snapshot tasks and selected system configuration on TrueNAS SCALE 25.10 with the official `truenas/truenas` provider. Everything that existed before was adopted import-only; new objects were created from reviewed plans. Datasets and shares that hold data have `prevent_destroy`.

## Before using it

- Check out the private `homelab-secrets` repository next to this one (`../homelab-secrets`). `network.tf` reads addresses from its `network.json`; the plan fails if the file is missing. Override the path with `TF_VAR_private_network_file`.
- The TrueNAS API key (`TF_VAR_truenas_api_key`) and the Telegram alert attributes (`TF_VAR_truenas_alert_attributes`) are in `homelab-secrets/truenas.yaml` (sops, admin key only). Run OpenTofu through `sops exec-env` so they reach it only as environment variables; never put them in this repository or a `.tfvars` file. From the repository root, inside the devenv shell (it provides `tofu` and `sops`):

  ```sh
  cd truenas/tofu
  sops exec-env ../../../homelab-secrets/truenas.yaml 'TF_VAR_truenas_insecure=true tofu plan -out=truenas.tfplan'
  ```

- The endpoint is the NAS address and its certificate has no IP SAN, so local runs need `TF_VAR_truenas_insecure=true` (or a certificate that covers the endpoint).
- Keep the provider lock file in Git; `.terraform/`, state and saved plans are ignored. State and plans contain the alert attributes: keep them local. There is no state backup: lost state is rebuilt by [re-import](../../docs/opentofu-state-recovery.md).

## Files

| File | Declares |
|---|---|
| `datasets.tf` | The `data` pool root dataset (imported, never created), `data/users`, `data/users/lc` and their root permissions |
| `media.tf` | `data/media` and `movies`, `books`, `documents`: datasets, non-recursive root permissions (`1000:1000` `775`), NFS shares 5–7 with Mapall `homelab` |
| `containers_backup.tf` | `data/backups/containers`: restic repository for the containers VM, `1000:1000` `770`, NFS share 11 restricted to `<containers-address>`, all clients mapped to `homelab` |
| `homeassistant.tf` | `data/backups` and `data/backups/homeassistant`: HAOS backups, `0:0` `770`, NFS share 10 with root mapped, no allow-list |
| `snapshots.tf` | `data/media/books`, Sunday 03:15, kept 30 days (task ID 1) |
| `accounts.tf`, `services.tf`, `system.tf`, `maintenance.tf`, `alerts.tf` | Settings adopted from the 25.10.8 export: see the [coverage review](../../docs/truenas-tofu-coverage.md) |
| `network.tf`, `provider.tf`, `variables.tf`, `versions.tf` | Private network inputs, provider connection, variables, pinned versions |

Permissions resources are non-recursive: they set the dataset root only and never change files below it. Removing one from state does not revert the permissions. The shares without an allow-list are reachable by any client that can reach the NAS; Unix modes limit file access.

## Imports and recovery

Each resource file keeps its `import` blocks at the top, above a `Desired state` divider. Imports are skipped for objects already in state, so they cost nothing in normal use and rebuild lost state through a reviewed import-only plan. The divider is a reading convention, not execution order, and the same plan can also propose changes: read it before applying. To create a new object, add its import block only after it exists.

The re-import was tested in isolation on 2026-11-28: 55 imported, then no changes ([exercise](../../docs/opentofu-state-recovery.md#truenas-exercise-2026-11-28)). With intact state, a fresh plan shows no changes (checked 2026-11-28).

## History

- **2026-11-11:** media datasets and shares imported (7 imported).
- **2026-11-13:** 33 more objects adopted from the export (accounts, services, system, maintenance, Telegram alert target ID 3); SSH hardened (`weak_ciphers = []`); snapshot tasks and the HAOS backup target created. The obsolete E-Mail and SNMP Trap targets are retired with a `removed` block (`destroy = false`), so they are never recreated.
- **2026-11-27:** `data/backups/containers` and NFS share 11 created (3 added).
- **2026-11-28:** `data/containers` (the old Debian VM's config mirror), its permissions, NFS share 9 and snapshot task 2 deleted: first `force_destroy = true` was applied (state only), then the resources were removed (4 destroyed).

The ZFS property inventory confirms the root's LZ4 compression, disabled access-time updates and POSIX ACL type and mode, plus the media parent's `1M` record size. They are declared on their source datasets so children keep inheriting them. The raw inventories are in the Git-ignored `truenas/inventory-exports/` directory.
