# Storage of the reinstalled host. The installer creates `local` and `local-lvm`
# (ext4 + LVM-thin, proxmox/install/answer.toml); OpenTofu adopts and adjusts them.

# --- Imports: objects the installer creates ---

import {
  to = proxmox_storage_directory.local
  id = "local"
}

import {
  to = proxmox_storage_lvmthin.local_lvm
  id = "local-lvm"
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

# Thin pool for guest disks, as created by the installer.
resource "proxmox_storage_lvmthin" "local_lvm" {
  id           = "local-lvm"
  volume_group = "pve"
  thin_pool    = "data"
  content      = ["images", "rootdir"]
  nodes        = []

  lifecycle {
    prevent_destroy = true
  }
}
