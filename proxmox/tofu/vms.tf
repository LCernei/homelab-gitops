# --- Imports: existing objects to adopt when absent from state ---
# Retained for state recovery; review the complete plan before any apply.

import {
  to = proxmox_virtual_environment_vm.haos
  id = "gmktecpve/201"
}

# --- Desired state ---

resource "proxmox_virtual_environment_vm" "haos" {
  name      = "haos"
  node_name = var.proxmox_node_name
  vm_id     = 201
  tags      = ["community-script"]
  on_boot   = true
  started   = true

  agent {
    enabled = true

    # HAOS guest-agent reporting should not block refresh/plan.
    wait_for_ip {
      disabled = true
    }
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 2048
  }

  bios    = "ovmf"
  machine = "q35"

  operating_system {
    type = "l26"
  }

  scsi_hardware = "virtio-scsi-pci"
  boot_order    = ["scsi0"]
  tablet_device = false

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 32
    discard      = "on"
    ssd          = true
  }

  efi_disk {
    datastore_id = "local-lvm"
    type         = "4m"
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = local.network.haos_mac_address
  }

  serial_device {
    device = "socket"
  }

  usb {
    host = "1a86:55d4"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [description, initialization]
  }
}
