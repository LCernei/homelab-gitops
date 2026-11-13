# Based on the user-provided TrueNAS 25.10.8 export, inspected 2026-11-13.
# Adoption must be import-only; review a fresh plan before any apply.

# --- Imports ---

import {
  to = truenas_network_config.main
  id = "network_config"
}

import {
  to = truenas_system_general.main
  id = "system_general"
}

import {
  to = truenas_system_advanced.main
  id = "system_advanced"
}

import {
  to = truenas_system_dataset.main
  id = "system_dataset"
}

import {
  to = truenas_resilver_config.main
  id = "resilver_config"
}

import {
  to = truenas_twofactor_auth.main
  id = "twofactor_auth"
}

# --- Desired state ---

resource "truenas_network_config" "main" {
  hostname    = "truenas"
  domain      = "local"
  ipv4gateway = ""
  ipv6gateway = ""
  nameserver1 = ""
  nameserver2 = ""
  nameserver3 = ""
  service_announcement = {
    mdns    = true
    wsd     = true
    netbios = true
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_system_general" "main" {
  # Preserve the live timezone shown in the user-provided plan (2026-11-13).
  timezone           = "Europe/Chisinau"
  kbdmap             = "us"
  ui_port            = 80
  ui_httpsport       = 443
  ui_httpsredirect   = false
  ui_consolemsg      = true
  ui_x_frame_options = "SAMEORIGIN"
  usage_collection   = false
  ds_auth            = false
  ui_address         = ["0.0.0.0"]
  ui_v6address       = ["::"]
  ui_allowlist       = []
  ui_httpsprotocols  = ["TLSv1.2", "TLSv1.3"]
  # The management certificate stays server-managed; no private key is copied.

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_system_advanced" "main" {
  consolemenu          = true
  serialconsole        = false
  advancedmode         = false
  autotune             = false
  debugkernel          = false
  uploadcrash          = true
  anonstats            = true
  fqdn_syslog          = false
  kdump_enabled        = false
  syslog_audit         = false
  serialport           = "ttyS0"
  serialspeed          = "9600"
  boot_scrub           = 7
  sysloglevel          = "F_INFO"
  kernel_extra_options = ""

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_system_dataset" "main" {
  pool = "data"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_resilver_config" "main" {
  enabled = false
  begin   = "18:00"
  end     = "09:00"
  weekday = [1, 2, 3, 4, 5, 6, 7]

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_twofactor_auth" "main" {
  enabled  = false
  window   = 0
  services = { ssh = false }

  lifecycle {
    prevent_destroy = true
  }
}
