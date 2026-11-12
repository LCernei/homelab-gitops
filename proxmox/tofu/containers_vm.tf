# --- Imports: existing objects to adopt when absent from state ---
# Retained for state recovery; review the complete plan before any apply.

import {
  to = proxmox_download_file.debian13_cloud_image
  id = "gmktecpve/local:import/debian-13-generic-amd64.qcow2"
}
import {
  to = proxmox_virtual_environment_file.containers_cloud_init
  id = "gmktecpve/local:snippets/debian13.yaml"
}
import {
  to = proxmox_virtual_environment_vm.containers
  id = "gmktecpve/200"
}

# --- Desired state ---

# Follow Debian's rolling latest Trixie generic cloud image for new VM builds.
# The generic flavor includes the standard kernel, with broad hardware-driver support.
# The Import content type must be enabled on PVE's `local` datastore.
locals {
  containers_lan_cidr = "<lan-cidr>"
}

resource "proxmox_download_file" "debian13_cloud_image" {
  content_type = "import"
  datastore_id = "local"
  node_name    = var.proxmox_node_name
  file_name    = "debian-13-generic-amd64.qcow2"
  url          = "https://ftp5.gwdg.de/pub/linux/debian/debian-cloud-image/cloud/trixie/latest/debian-13-generic-amd64.qcow2"
  overwrite    = true
}

# The snippet content type must be enabled on PVE's `local` datastore.
resource "proxmox_virtual_environment_file" "containers_cloud_init" {
  content_type = "snippets"
  datastore_id = "local"
  node_name    = var.proxmox_node_name

  # Ensure local storage accepts snippets and has its content directories before upload.
  depends_on = [proxmox_storage_directory.local]

  source_raw {
    data = file("${path.module}/cloud-init/debian13.yaml")

    file_name = "debian13.yaml"
  }
}

resource "proxmox_virtual_environment_vm" "containers" {
  name        = "containers"
  description = "Debian 13 container services host, provisioned with OpenTofu and Cloud-Init."
  node_name   = var.proxmox_node_name
  vm_id       = 200
  tags        = ["containers", "cloud-init"]
  on_boot     = true
  started     = true

  startup {
    up_delay = 30
  }

  agent {
    enabled = true

    wait_for_ip {
      ipv4  = true
      cidrs = [local.containers_lan_cidr]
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
    import_from  = proxmox_download_file.debian13_cloud_image.id
    interface    = "scsi0"
    size         = 40
    discard      = "on"
    ssd          = true
  }

  initialization {
    datastore_id      = "local-lvm"
    interface         = "ide2"
    user_data_file_id = proxmox_virtual_environment_file.containers_cloud_init.id

    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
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

}

output "containers_ipv4" {
  description = "Containers VM guest-agent IPv4 address in the LAN CIDR, for Ansible targeting."
  value = try(one([
    for address in flatten(proxmox_virtual_environment_vm.containers.ipv4_addresses) : address
    if cidrcontains(local.containers_lan_cidr, address)
  ]), null)
}
