# Based on the user-provided ZFS property inventory, inspected 2026-11-13.
# The data pool already exists. Import its root dataset; never create a new pool.

# --- Imports ---

import {
  to = truenas_dataset.root
  id = "data"
}
import {
  to = truenas_dataset.users
  id = "data/users"
}
import {
  to = truenas_dataset.lc_home
  id = "data/users/lc"
}
import {
  to = truenas_filesystem_permissions.users
  id = "/mnt/data/users"
}
import {
  to = truenas_filesystem_permissions.lc_home
  id = "/mnt/data/users/lc"
}

# --- Desired state ---

resource "truenas_dataset" "root" {
  name        = "data"
  compression = "lz4"
  atime       = "OFF"
  acltype     = "posix"
  aclmode     = "DISCARD"
  # These are ZFS properties, not filesystem ownership or actual ACL entries.
  # Children inherit these settings unless they have an explicit override.
  # The provider does not expose the observed xattr/aclinherit properties.

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "users" {
  name   = "${truenas_dataset.root.name}/users"
  copies = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "lc_home" {
  name = "${truenas_dataset.users.name}/lc"
  # Keep inherited ZFS properties.

  lifecycle {
    prevent_destroy = true
  }
}

# User-provided getfacl inventory, inspected 2026-11-13: basic entries only,
# with no named users/groups, mask entry, or default ACL to reproduce.
resource "truenas_filesystem_permissions" "users" {
  path      = truenas_dataset.users.mountpoint
  uid       = 0
  gid       = 0
  mode      = "755"
  recursive = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_filesystem_permissions" "lc_home" {
  path      = truenas_dataset.lc_home.mountpoint
  uid       = 3001
  gid       = 3001
  mode      = "774"
  recursive = false
  # Preserve the observed directory mode, including no traverse bit for others.

  lifecycle {
    prevent_destroy = true
  }
}
