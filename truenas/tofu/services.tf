# Based on the user-provided TrueNAS 25.10.8 export, inspected 2026-11-13.
# Adoption must be import-only; review a fresh plan before any apply.

# --- Imports ---

import {
  to = truenas_nfs_config.main
  id = "nfs_config"
}

import {
  to = truenas_ssh_config.main
  id = "ssh_config"
}

import {
  for_each = local.service_boot_flags
  to       = truenas_service.boot[each.key]
  id       = each.key
}

# --- Desired state ---

locals {
  service_boot_flags = {
    cifs        = false,
    ftp         = false,
    iscsitarget = false,
    nfs         = true,
    snmp        = false,
    ssh         = true,
    ups         = false,
    nvmet       = false
  }
}

resource "truenas_nfs_config" "main" {
  servers           = 0
  protocols         = ["NFSV3", "NFSV4"]
  bindip            = []
  allow_nonroot     = false
  v4_krb            = false
  mountd_log        = false
  statd_lockd_log   = false
  userd_manage_gids = false
  rdma              = false
  v4_domain         = ""
  mountd_port       = 0
  rpcstatd_port     = 0
  rpclockd_port     = 0

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_ssh_config" "main" {
  tcpport               = 22
  bindiface             = []
  passwordauth          = false
  kerberosauth          = false
  tcpfwd                = false
  compression           = false
  password_login_groups = []
  weak_ciphers          = []
  sftp_log_level        = ""
  sftp_log_facility     = ""
  # Disable optional weak ciphers; use the server's modern default cipher set.
  # SSH host keys and authorized_keys remain outside Git.

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_service" "boot" {
  for_each = local.service_boot_flags
  name     = each.key
  enabled  = each.value
  # The export records boot enablement, not current running state.

  lifecycle {
    prevent_destroy = true
  }
}
