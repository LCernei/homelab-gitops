# --- Imports ---
# IDs recorded from local state on 2026-11-13; verify on recovery.
import {
  to = truenas_periodic_snapshot_task.books
  id = "1"
}
import {
  to = truenas_periodic_snapshot_task.containers
  id = "2"
}

# --- Desired state ---
# Schedules use the NAS timezone: Europe/Chisinau.
# Non-recursive includes all folders/files in each dataset, but not child datasets.

resource "truenas_periodic_snapshot_task" "containers" {
  dataset        = truenas_dataset.containers.name
  enabled        = true
  recursive      = false
  exclude        = []
  allow_empty    = true
  lifetime_value = 14
  lifetime_unit  = "DAY"
  naming_schema  = "auto-containers-%Y-%m-%d_%H-%M"

  schedule = {
    minute = "0"
    hour   = "3"
    dom    = "*"
    month  = "*"
    dow    = "*"
    begin  = "00:00"
    end    = "23:59"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_periodic_snapshot_task" "books" {
  dataset        = truenas_dataset.books.name
  enabled        = true
  recursive      = false
  exclude        = []
  allow_empty    = true
  lifetime_value = 30
  lifetime_unit  = "DAY"
  naming_schema  = "auto-books-%Y-%m-%d_%H-%M"

  schedule = {
    minute = "15"
    hour   = "3"
    dom    = "*"
    month  = "*"
    dow    = "7"
    begin  = "00:00"
    end    = "23:59"
  }

  lifecycle {
    prevent_destroy = true
  }
}
