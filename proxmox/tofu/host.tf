# Node-level settings of the reinstalled host. The installer (proxmox/install/answer.toml)
# already writes the same hostname, address, DNS and time zone; declaring them here makes
# OpenTofu the source and shows drift. /etc/hosts is left to the installer: the provider
# replaces the whole file, and pmxcfs needs the node's own entry.

# --- Imports: objects the installer creates ---

import {
  to = proxmox_network_linux_bridge.vmbr0
  id = "${var.proxmox_node_name}:vmbr0"
}

import {
  to = proxmox_cluster_options.datacenter
  id = "cluster"
}

# --- Desired state ---

# APT: no-subscription repository on, enterprise PVE and Ceph repositories off
# (they fail `apt update` without a subscription). PVE 9 ships them as deb822
# files; check the paths and indexes in the first plan after the reinstall.
resource "proxmox_apt_standard_repository" "no_subscription" {
  node   = var.proxmox_node_name
  handle = "no-subscription"
}

resource "proxmox_apt_repository" "enterprise" {
  node      = var.proxmox_node_name
  file_path = "/etc/apt/sources.list.d/pve-enterprise.sources"
  index     = 0
  enabled   = false
}

resource "proxmox_apt_repository" "ceph_enterprise" {
  node      = var.proxmox_node_name
  file_path = "/etc/apt/sources.list.d/ceph.sources"
  index     = 0
  enabled   = false
}

# Datacenter options (/etc/pve/datacenter.cfg). The installer writes only the keyboard
# layout; everything else stays at PVE defaults. Notification targets and matchers are
# not in the provider: see proxmox/scripts/notifications.sh.
resource "proxmox_cluster_options" "datacenter" {
  keyboard = "en-us"
}

resource "proxmox_virtual_environment_dns" "node" {
  node_name = var.proxmox_node_name
  domain    = local.network.domain
  servers   = [local.network.dns_server]
}

resource "proxmox_virtual_environment_time" "node" {
  node_name = var.proxmox_node_name
  time_zone = "Europe/Chisinau"
}

# Management bridge on the wired NIC, static address (as on the old host). The 9.3
# installer kept the kernel name enp3s0 (no nic0 pinning without a pinning section
# in answer.toml); the old host used nic0.
resource "proxmox_network_linux_bridge" "vmbr0" {
  node_name = var.proxmox_node_name
  name      = "vmbr0"
  address   = "${local.network.pve_address}/${split("/", local.network.lan_cidr)[1]}"
  gateway   = local.network.gateway
  ports     = ["enp3s0"]
  autostart = true

  lifecycle {
    prevent_destroy = true
  }
}
