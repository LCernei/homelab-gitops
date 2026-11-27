# Home Assistant OS, VM 201. Created fresh on the reinstalled host from the official
# HAOS qcow2 image, then restored from the latest HA backup on TrueNAS (onboarding UI).
#
# PVE's download-url API cannot decompress .xz, so the image is decompressed on the
# laptop and uploaded by OpenTofu (README: "HAOS image"):
#   TF_VAR_haos_image_path=/path/to/haos_ova-<version>.qcow2
# Unset it after VM 201 exists: the uploaded copy in `local` is then removed, and the
# VM disk is unaffected.

variable "haos_image_path" {
  description = "Local path to a decompressed haos_ova-<version>.qcow2. Needed only to create VM 201; null removes the uploaded image."
  type        = string
  default     = null
}

# --- Desired state ---

resource "proxmox_virtual_environment_file" "haos_image" {
  count = var.haos_image_path == null ? 0 : 1

  content_type = "import"
  datastore_id = proxmox_storage_directory.local.id
  node_name    = var.proxmox_node_name

  source_file {
    path      = var.haos_image_path
    file_name = "haos.qcow2"
  }
}

resource "proxmox_virtual_environment_vm" "haos" {
  name        = "haos"
  description = "Home Assistant OS. Restore from the latest backup on TrueNAS (docs/backups.md)."
  node_name   = var.proxmox_node_name
  vm_id       = 201
  tags        = ["haos"]
  on_boot     = true
  started     = true

  # The image must be uploaded before the VM imports it (first apply only).
  depends_on = [proxmox_virtual_environment_file.haos_image]

  agent {
    enabled = true

    # HAOS guest-agent reporting should not block refresh/plan.
    wait_for_ip {
      disabled = true
    }
  }

  cpu {
    cores = 2
    type  = "host"
  }

  memory {
    dedicated = 2048
  }

  bios    = "ovmf"
  machine = "q35"

  operating_system {
    type = "l26"
  }

  # HAOS does not support Secure Boot: no pre-enrolled keys.
  efi_disk {
    datastore_id      = proxmox_storage_lvmthin.local_lvm.id
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = false
  }

  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]
  tablet_device = false

  disk {
    datastore_id = proxmox_storage_lvmthin.local_lvm.id
    import_from  = "${proxmox_storage_directory.local.id}:import/haos.qcow2"
    interface    = "scsi0"
    size         = 32
    discard      = "on"
    ssd          = true
    iothread     = true
  }

  network_device {
    bridge      = proxmox_network_linux_bridge.vmbr0.name
    model       = "virtio"
    mac_address = local.network.haos_mac_address
  }

  serial_device {
    device = "socket"
  }

  usb {
    mapping = proxmox_hardware_mapping_usb.haos_radio.name
    usb3    = true
  }

  lifecycle {
    prevent_destroy = true
    # The image is only the install source; removing it later must not touch the disk.
    ignore_changes = [disk[0].import_from]
  }
}
