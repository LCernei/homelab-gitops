# TrueNAS OpenTofu/Terraform

This OpenTofu configuration manages selected datasets and NFS shares on TrueNAS SCALE 25.10.4. It uses the official `truenas/truenas` provider. Existing datasets and shares have `prevent_destroy` enabled.

## Before using it

- Create a TrueNAS API key for the provider and supply it as `TF_VAR_truenas_api_key`. Do not put the key in this repository or in a `.tfvars` file that could be committed.
- If the NAS certificate is self-signed, set `TF_VAR_truenas_insecure=true` for the local run, or configure a trusted CA instead.
- State and provider lock files belong to this workspace; `.terraform/` and state files are ignored by Git. Back up state securely after importing.

## Existing resources and state

The four existing media datasets and three NFS shares were imported into local OpenTofu state on 2026-11-11. The import-only apply reported `7 imported, 0 added, 0 changed, 0 destroyed`. Importing recorded the existing objects in state; it did not modify their settings or copy data. The state is local, ignored by Git, and still needs a secure backup outside this checkout.

The NFS allow-lists are currently empty, matching TrueNAS. Empty lists allow all clients that can reach the server. Restrict them only after confirming the stable IPs of the intended clients.

Container app data now lives in `data/containers`, with its NFS share mounted on Debian at `/mnt/data/containers`. The user moved the data manually. A read-only comparison found all five service directories only in the destination. The user reports applying the OpenTofu cleanup for the former empty dataset and share; a read-only check confirmed the dataset no longer exists. The Debian guest's old mount and fstab entry are removed. No containers were running during the check. The target backup dataset is `data/backups/containers`; app data is not yet a verified backup.

`containers.tf` declares Unix permissions for the dataset mountpoint as UID/GID 1000 and mode `770` (owner and group can read, write, and traverse; other users have no access). The user reported that the reviewed permissions plan applied successfully; verify the effective permissions on TrueNAS. The permissions resource is protected from being forgotten accidentally. The provider applies this to the filesystem path; removing the resource from OpenTofu state does not revert the permissions.

The containers app-data NFS share is declared as read/write with empty host and network allow-lists, matching the existing shares. This means any client that can reach TrueNAS can request the export. The user reported applying the share successfully. The dataset's `770` Unix mode limits file access to UID/GID 1000.

Backup datasets and snapshot schedules are not yet declared here. Add them after the NAS backup-share permissions and retention are decided.
