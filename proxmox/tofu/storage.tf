# Storage of the reinstalled host. The ZFS install (proxmox/install/answer.toml) creates
# `local` (directory on rpool/var-lib-vz) and `local-zfs` (zvols on rpool/data);
# OpenTofu adopts and adjusts them.

# --- Imports: objects the installer creates ---

import {
  to = proxmox_storage_directory.local
  id = "local"
}

import {
  to = proxmox_storage_zfspool.local_zfs
  id = "local-zfs"
}

# --- Desired state ---

# Directory storage at /var/lib/vz. Adds `snippets` (VM 200 Cloud-Init) and
# `import` (cloud and HAOS images) to the installer's content types.
resource "proxmox_storage_directory" "local" {
  id   = "local"
  path = "/var/lib/vz"

  content = ["backup", "import", "iso", "snippets", "vztmpl"]
  nodes   = []
  shared  = false

  # Populate the standard content directories, including /var/lib/vz/snippets.
  create_subdirs = true

  lifecycle {
    prevent_destroy = true
  }
}

# Guest disks as sparse zvols, as created by the installer.
resource "proxmox_storage_zfspool" "local_zfs" {
  id             = "local-zfs"
  zfs_pool       = "rpool/data"
  content        = ["images", "rootdir"]
  thin_provision = true
  nodes          = []

  lifecycle {
    prevent_destroy = true
  }
}
