# --- Imports: existing objects to adopt when absent from state ---
# IDs recorded from local state after creation; verify against the NAS on recovery.

import {
  to = truenas_dataset.backups
  id = "data/backups"
}
import {
  to = truenas_dataset.homeassistant
  id = "data/backups/homeassistant"
}
import {
  to = truenas_filesystem_permissions.homeassistant
  id = "/mnt/data/backups/homeassistant"
}
import {
  to = truenas_nfs_share.homeassistant
  id = "10"
}

# --- Desired state ---

resource "truenas_dataset" "backups" {
  name        = "${truenas_dataset.root.name}/backups"
  compression = "lz4"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "homeassistant" {
  name        = "${truenas_dataset.backups.name}/homeassistant"
  compression = "lz4"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "homeassistant" {
  path      = truenas_dataset.homeassistant.mountpoint
  uid       = 0
  gid       = 0
  mode      = "770"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "homeassistant" {
  path    = truenas_dataset.homeassistant.mountpoint
  comment = "Home Assistant OS backups"
  enabled = true
  ro      = false

  # Intentionally unrestricted by client host/network, per user decision.
  hosts    = []
  networks = []
  security = ["SYS"]

  # HAOS Supervisor writes backups as root. Allow that identity on this export
  # without creating a separate NAS account or changing other NFS shares.
  maproot_user  = "root"
  maproot_group = "root"

  depends_on = [truenas_filesystem_permissions.homeassistant]

  lifecycle {
    prevent_destroy = true
  }
}

output "homeassistant_nfs_path" {
  description = "Remote share path for HAOS network storage with usage Backup."
  value       = truenas_nfs_share.homeassistant.path
}
