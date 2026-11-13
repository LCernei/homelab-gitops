# --- Imports: existing objects to adopt when absent from state ---
# Retained for state recovery; review the complete plan before any apply.
# NFS share ID 9 is recorded in local state; recheck it after NAS/share recreation.

import {
  to = truenas_dataset.containers
  id = "data/containers"
}
import {
  to = truenas_filesystem_permissions.containers
  id = "/mnt/data/containers"
}
import {
  to = truenas_nfs_share.containers
  id = "9"
}

# --- Desired state ---

resource "truenas_dataset" "containers" {
  name = "${truenas_dataset.root.name}/containers"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "containers" {
  path      = truenas_dataset.containers.mountpoint
  uid       = 1000
  gid       = 1000
  mode      = "770"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "containers" {
  path     = truenas_dataset.containers.mountpoint
  enabled  = true
  hosts    = []
  networks = []
  ro       = false

  lifecycle {
    prevent_destroy = true
  }
}
