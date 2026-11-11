# Adopt Proxmox's built-in directory storage and allow Cloud-Init snippets.
# Import the existing storage before applying; do not create a second `local`.
resource "proxmox_storage_directory" "local" {
  id   = "local"
  path = "/var/lib/vz"

  # Preserve the content types observed on PVE and add snippets for Cloud-Init.
  content = ["backup", "import", "iso", "snippets", "vztmpl"]
  nodes   = []
  shared  = false

  # Populate the standard content directories, including /var/lib/vz/snippets.
  create_subdirs = true

  lifecycle {
    prevent_destroy = true
  }
}

import {
  to = proxmox_storage_directory.local
  id = "local"
}
