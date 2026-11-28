# TrueNAS OpenTofu/Terraform

This OpenTofu configuration declares datasets, NFS shares, and selected system configuration on TrueNAS SCALE. The latest offline source is the user-provided 25.10.8 export (2026-11-13). It uses the official `truenas/truenas` provider. Existing datasets and shares have `prevent_destroy` enabled.

## Before using it

- Check out the private `homelab-secrets` repository next to this one (`../homelab-secrets`). `network.tf` reads addresses and MACs from its `network.json`; the plan fails if the file is missing. Override the path with `TF_VAR_private_network_file`.
- The provider's TrueNAS API key is `TF_VAR_truenas_api_key` in `homelab-secrets/truenas.yaml` (SOPS, admin key only). Run OpenTofu through `sops exec-env` so the key reaches it only as an environment variable; never put it in this repository or a `.tfvars` file:

  ```sh
  cd truenas/tofu
  sops exec-env ../../../homelab-secrets/truenas.yaml 'TF_VAR_truenas_insecure=true tofu plan -out=truenas.tfplan'
  ```
- If the NAS certificate is self-signed, set `TF_VAR_truenas_insecure=true` for the local run, or configure a trusted CA instead.
- Keep the provider lock file in Git; `.terraform/` and state files are ignored. Preserve local state during normal work. The chosen state-loss policy is [re-import from surviving live resources](../../docs/opentofu-state-recovery.md) instead of external state backups.

## Existing resources and state

The four existing media datasets and three NFS shares were imported into local OpenTofu state on 2026-11-11. The import-only apply reported `7 imported, 0 added, 0 changed, 0 destroyed`. Importing recorded the existing objects in state; it did not modify their settings or copy data. The state is local and ignored by Git. The user chooses to reconstruct lost state through imports; the [recovery procedure](../../docs/opentofu-state-recovery.md) covers all currently declared datasets, permissions, and shares. Verify live share IDs first; a complete recovery test is still pending.

The NFS allow-lists are currently empty, matching TrueNAS. Empty lists allow all clients that can reach the server. Restrict them only after confirming the stable IPs of the intended clients.

`media.tf` declares non-recursive filesystem permissions for the `data/media` parent and its `books`, `movies`, and `documents` child datasets. A read-only SSH inspection on 2026-11-12 found each dataset root owned by UID/GID 1000 with mode `775` and only the basic POSIX owner/group/other ACL entries. These resources preserve those observed root permissions; they do not recursively change media files. Review the user-run plan before applying the four permission resources.

Container app data now lives in `data/containers`, with its NFS share mounted on Debian at `/mnt/data/containers`. The user moved the data manually. A read-only comparison found all five service directories only in the destination. The user reports applying the OpenTofu cleanup for the former empty dataset and share; a read-only check confirmed the dataset no longer exists. The Debian guest's old mount and fstab entry are removed. No containers were running during the check. The current tracked app configurations use local directories and mirror them to `data/containers`; a manual config mirror and app-config restore have worked (user-reported). A separate `data/backups/containers` dataset remains optional.

`containers.tf` declares Unix permissions for the dataset mountpoint as UID/GID 1000 and mode `770` (owner and group can read, write, and traverse; other users have no access). The user reported that the reviewed permissions plan applied successfully; verify the effective permissions on TrueNAS. The permissions resource is protected from being forgotten accidentally. The provider applies this to the filesystem path; removing the resource from OpenTofu state does not revert the permissions.

The containers app-data NFS share remains read/write with empty host and network allow-lists, matching the existing shares. The dataset's `770` Unix mode limits file access to UID/GID 1000. The Debian host's Docker and containerd systemd units include the local `debian` group (GID 1000) as a supplementary group, so root-squashed NFS requests from the container runtime can use the existing group permissions without adding NAS-side user mappings.

`homeassistant.tf` declares a new HAOS backup target: the `data/backups` parent and `data/backups/homeassistant` child dataset, root-owned directory permissions (`0:0`, mode `770`), and a read/write NFS share. Host/network allow-lists are intentionally empty; Maproot User/Group are `root` so HAOS Supervisor can write without a dedicated NAS account. All four resources are tracked in local state; HAOS setup and a successful NAS backup are user-confirmed (2026-11-13). Recovery imports are retained, including NFS share ID 10. See the [HAOS setup and plan expectations](../../docs/backups.md#haos-network-backup-target). Do not change the Debian automounts for this target; HAOS manages its own mount. Container/PVE backup datasets and snapshot schedules remain planned.

`containers_backup.tf` declares the restic repository target for the NixOS containers VM: dataset `data/backups/containers`, permissions `1000:1000` mode `770`, and an NFS share restricted to `containers_address` from `network.json`, with all clients mapped to `homelab` (restic runs as root on the VM). The reviewed plan (3 to add, 0 to change, 0 to destroy) was applied by the user on 2026-11-27; recovery imports are retained, including NFS share ID 11. Nothing mounts it until restic is enabled (NixOS plan Phase 4). See the [NixOS containers plan](../../docs/nixos-containers-plan.md#phase-2-notes).

## Import and desired-state layout

Each resource file groups its retained `import` blocks at the top, above a `Desired state` comment divider. Imports are skipped for objects already tracked at their resource addresses. This supports reconstruction of lost local state through a reviewed import-only plan and apply; see the [state recovery procedure](../../docs/opentofu-state-recovery.md). The divider is a reading convention, not execution order. The same plan can also propose remote changes, so inspect it before applying. For intentional creation of an absent object, adjust its import block in the separately reviewed build change.

## Configuration adopted from the export

The [coverage review](../../docs/truenas-tofu-coverage.md) describes the 33 additional existing objects declared in `accounts.tf`, `services.tf`, `system.tf`, `maintenance.tf`, `alerts.tf`, and `datasets.tf`. The latter uses the supplied ZFS property inventory to adopt the pool root and two user datasets. The user reported successful adoption on 2026-11-13: 33 imported, 0 added, 0 changed, 0 destroyed. Media exports now explicitly preserve their existing `homelab` Mapall mapping.

The obsolete E-Mail/SNMP Trap definitions have been retired using a `removed` block with `destroy = false`. Older state entries can be forgotten without deleting remote objects; neither target will be recreated. The fresh export supplies the existing Telegram target, ID 3, name `telegram`, enabled at NOTICE severity; its import-only apply is user-confirmed, and local state confirms adoption. Its bot token and chat IDs are provided through sensitive `truenas_alert_attributes["telegram"]`, stored as `TF_VAR_truenas_alert_attributes` in `homelab-secrets/truenas.yaml` (moved there from the ignored `export.auto.tfvars.json` on 2026-11-28). Local state and plans also contain it and need protection. The export and secret seed were not copied into the repository. User passwords and SSH keys remain external; imports preserve them.

The completed adoption was import-only. With intact state and no subsequent drift or definition changes, a fresh plan should now show no changes. Review the exact plan before applying. Preserve live settings during adoption: the user-provided plan shows timezone `Europe/Chisinau`, superseding `America/Los_Angeles` in the older export. The requested SSH hardening now sets `weak_ciphers = []`; local state confirms it is applied. SSH access after hardening is user-confirmed (2026-11-13). No new snapshot tasks, pool layout changes, or extra dataset permissions were inferred from this export.

The ZFS property inventory confirms the root's LZ4 compression, disabled access-time updates, and POSIX ACL type/mode, plus the media parent's `1M` record size. These are declared at their original source datasets so children keep inheriting them. Explicit `copies=1` settings are preserved. The provider does not expose `xattr` or `aclinherit`; the supplied numeric ACL inventory now confirms user dataset root ownership and modes, declared non-recursively as `0:0`/`755` and `3001:3001`/`774`. The raw `data-zfs-properties.txt` and `data-users-acls.txt` files are stored in the Git-ignored `truenas/inventory-exports/` directory.

## Snapshot policy

`snapshots.tf` manages two tasks only: `data/containers` daily at 03:00 with 14-day retention, and `data/media/books` Sunday at 03:15 with 30-day retention (`Europe/Chisinau`). They include ordinary folders but not child datasets, and allow snapshots when unchanged. Snapshot cleanup follows scheduled processing; weekly books snapshots can remain beyond 30 days until the next cleanup run. Local state confirms books ID 1 and containers ID 2, with recovery imports now retained. Snapshot operation is user-confirmed (2026-11-13); manual versus scheduled execution was not specified.

Telegram alert delivery is user-confirmed. Its target now has an import block for ID 3 and private bot attributes; the import-only apply is user-confirmed and local state confirms adoption; E-Mail/SNMP Trap definitions are retired and will not be recreated.
