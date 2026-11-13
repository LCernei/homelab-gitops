# Based on the user-provided TrueNAS 25.10.8 export, inspected 2026-11-13.
# Adoption must be import-only; review a fresh plan before any apply.

# --- Imports ---

import {
  for_each = local.accounts
  to       = truenas_group.local[each.key]
  id       = tostring(each.value.group_id)
}
import {
  for_each = local.accounts
  to       = truenas_user.local[each.key]
  id       = tostring(each.value.user_id)
}

# --- Desired state ---

locals {
  accounts = {
    truenas_admin = {
      user_id           = 33,
      group_id          = 43,
      uid               = 950,
      gid               = 950,
      full_name         = "Local Administrator",
      home              = "/home/truenas_admin",
      shell             = "/usr/bin/zsh",
      password_disabled = false,
      locked            = false,
      smb               = false,
      admin             = true,
      sudo_commands = [
        "ALL"
      ],
      sudo_commands_nopasswd = []
    },
    lc = {
      user_id           = 72,
      group_id          = 111,
      uid               = 3001,
      gid               = 3001,
      full_name         = "lc",
      home              = "/mnt/data/users/lc",
      shell             = "/usr/bin/zsh",
      password_disabled = false,
      locked            = false,
      smb               = true,
      admin             = true,
      sudo_commands = [
        "ALL"
      ],
      sudo_commands_nopasswd = []
    },
    homelab = {
      user_id                = 73,
      group_id               = 113,
      uid                    = 1000,
      gid                    = 1000,
      full_name              = "homelab",
      home                   = "/var/empty",
      shell                  = "/usr/sbin/nologin",
      password_disabled      = true,
      locked                 = false,
      smb                    = false,
      admin                  = false,
      sudo_commands          = [],
      sudo_commands_nopasswd = []
    }
  }
}

# Look up the built-in group rather than assuming its database ID on a new NAS.
data "truenas_group" "administrators" {
  name = "builtin_administrators"
}

resource "truenas_group" "local" {
  for_each               = local.accounts
  name                   = each.key
  gid                    = each.value.gid
  smb                    = false
  sudo_commands          = []
  sudo_commands_nopasswd = []

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_user" "local" {
  for_each               = local.accounts
  username               = each.key
  uid                    = each.value.uid
  full_name              = each.value.full_name
  group                  = truenas_group.local[each.key].id
  groups                 = each.value.admin ? [data.truenas_group.administrators.id] : []
  home                   = each.key == "lc" ? truenas_dataset.lc_home.mountpoint : each.value.home
  shell                  = each.value.shell
  password_disabled      = each.value.password_disabled
  locked                 = each.value.locked
  smb                    = each.value.smb
  ssh_password_enabled   = false
  sudo_commands          = each.value.sudo_commands
  sudo_commands_nopasswd = each.value.sudo_commands_nopasswd
  # Import preserves passwords and SSH keys. Neither is reconstructed from Git.

  lifecycle {
    prevent_destroy = true
  }
}
