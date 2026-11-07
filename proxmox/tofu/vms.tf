# Import the existing guests. These blocks do not create or change VMs during
# `tofu plan`; a reviewed `tofu apply` is required to record them in state.
import {
  to = proxmox_virtual_environment_vm.docker
  id = "gmktecpve/200"
}

import {
  to = proxmox_virtual_environment_vm.haos
  id = "gmktecpve/201"
}

import {
  to = proxmox_virtual_environment_vm.debian13_template
  id = "gmktecpve/9000"
}

resource "proxmox_virtual_environment_vm" "docker" {
  name      = "docker"
  node_name = var.proxmox_node_name
  vm_id     = 200
  on_boot   = true
  started   = true

  startup {
    up_delay = 30
  }

  agent {
    enabled = true

    # Avoid blocking refresh/plan on guest-agent IP reporting.
    wait_for_ip {
      disabled = true
    }
  }

  cpu {
    cores = 4
    type  = "host"
  }

  memory {
    dedicated = 6144
  }

  operating_system {
    type = "l26"
  }

  scsi_hardware = "virtio-scsi-pci"
  boot_order    = ["scsi0"]

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 20
    discard      = "on"
    ssd          = true
  }

  initialization {
    datastore_id = "local-lvm"
    interface    = "ide2"
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = "<containers-mac>"
  }

  hostpci {
    device  = "hostpci0"
    mapping = "iGPU"
    rombar  = true
  }

  lifecycle {
    prevent_destroy = true
    # Preserve the existing UI description without managing its contents.
    ignore_changes = [description, initialization]
  }
}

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
    mac_address = "<haos-mac>"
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

resource "proxmox_virtual_environment_vm" "debian13_template" {
  name      = "debian13-cloudinit-template"
  node_name = var.proxmox_node_name
  vm_id     = 9000
  template  = true
  on_boot   = false
  started   = false

  agent {
    enabled = true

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

  operating_system {
    type = "l26"
  }

  scsi_hardware = "virtio-scsi-pci"
  boot_order    = ["scsi0"]

  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    size         = 3
    discard      = "on"
    ssd          = true
  }

  initialization {
    datastore_id = "local-lvm"
    interface    = "ide2"
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = "<vm-mac>"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [description, initialization]
  }
}
