# restic repository for the NixOS containers VM (nixos/modules/backups.nix).
# The VM mounts this export at /mnt/backups/containers; containers never mount it.

# --- Imports: existing objects to adopt when absent from state ---
# IDs recorded from local state after creation (2026-11-27); verify against the NAS on recovery.

import {
  to = truenas_dataset.containers_backup
  id = "data/backups/containers"
}
import {
  to = truenas_filesystem_permissions.containers_backup
  id = "/mnt/data/backups/containers"
}
import {
  to = truenas_nfs_share.containers_backup
  id = "11"
}

# --- Desired state ---

resource "truenas_dataset" "containers_backup" {
  name        = "${truenas_dataset.backups.name}/containers"
  compression = "lz4"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "containers_backup" {
  path      = truenas_dataset.containers_backup.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "770"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "containers_backup" {
  path    = truenas_dataset.containers_backup.mountpoint
  comment = "restic repository for the containers VM"
  enabled = true
  ro      = false

  # Only the containers VM may mount the backup repository.
  hosts    = [local.network.containers_address]
  networks = []
  security = ["SYS"]

  # restic runs as root on the VM. Map every client identity to the service
  # account that owns the dataset, as for the media shares.
  mapall_user  = truenas_user.local["homelab"].username
  mapall_group = truenas_group.local["homelab"].name

  depends_on = [truenas_filesystem_permissions.containers_backup]

  lifecycle {
    prevent_destroy = true
  }
}
