# Based on the user-provided TrueNAS 25.10.8 export, inspected 2026-11-13.
# Adoption must be import-only; review a fresh plan before any apply.

# --- Imports ---

import {
  for_each = local.ntp_servers
  to       = truenas_ntp_server.main[each.key]
  id       = each.key
}
import {
  to = truenas_scrub_task.data
  id = "1"
}

# --- Desired state ---

locals {
  ntp_servers = {
    "1" : "0.debian.pool.ntp.org",
    "2" : "1.debian.pool.ntp.org",
    "3" : "2.debian.pool.ntp.org"
  }
}

data "truenas_pool" "data" {
  name = "data"
}

resource "truenas_ntp_server" "main" {
  for_each = local.ntp_servers
  address  = each.value
  burst    = false
  iburst   = true
  prefer   = false
  minpoll  = 6
  maxpoll  = 10

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_scrub_task" "data" {
  pool        = data.truenas_pool.data.id
  threshold   = 35
  description = ""
  enabled     = true
  # Sunday midnight in the NAS timezone; threshold is 35 days.
  schedule = {
    minute = "00"
    hour   = "00"
    dom    = "*"
    month  = "*"
    dow    = "7"
  }

  lifecycle {
    prevent_destroy = true
  }
}
