# --- Imports ---
# Telegram ID recorded from the fresh export on 2026-11-13.
import {
  to = truenas_alert_service.telegram
  id = "3"
}

# Retire the obsolete E-Mail/SNMP Trap definitions without deleting remote
# objects if an older state still tracks them. Do not recreate them on refresh.
removed {
  from = truenas_alert_service.main

  lifecycle {
    destroy = false
  }
}

# --- Desired state ---

resource "truenas_alert_service" "telegram" {
  name       = "telegram"
  enabled    = true
  level      = "NOTICE"
  attributes = var.truenas_alert_attributes["telegram"]

  lifecycle {
    prevent_destroy = true
  }
}
