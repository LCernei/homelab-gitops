# OpenTofu's own API user. proxmox/install/first-boot.sh creates the user, the ACL and
# the token before OpenTofu can run; this file adopts the user and declares the ACL.
#
# Administrator on / rather than a scoped role: managing users, ACLs, storage, network
# and APT needs Permissions.Modify and Sys.Modify, which already amount to full access.
#
# The token (tofu@pve!tofu) stays unmanaged: OpenTofu authenticates with it, its secret
# cannot be read back, and a planned replacement would lock OpenTofu out.

# --- Imports: objects first-boot.sh creates ---

import {
  to = proxmox_virtual_environment_user.tofu
  id = "tofu@pve"
}

# --- Desired state ---

resource "proxmox_virtual_environment_user" "tofu" {
  user_id = "tofu@pve"
  comment = "OpenTofu (homelab-gitops proxmox/tofu)"
  enabled = true

  lifecycle {
    prevent_destroy = true
  }
}

# PVE's ACL update is idempotent, so declaring the ACL first-boot.sh set needs no import.
resource "proxmox_acl" "tofu_admin" {
  path      = "/"
  user_id   = proxmox_virtual_environment_user.tofu.user_id
  role_id   = "Administrator"
  propagate = true

  lifecycle {
    prevent_destroy = true
  }
}
