# No import blocks: this definition targets the reinstalled host with fresh
# state, where VM 200, the cloud image and the snippet do not exist yet.
# The old Debian VM (legacy BIOS, single disk) stays behind on the old host.

# --- Desired state ---

# Follow Debian's rolling latest Trixie generic cloud image for new VM builds.
# The generic flavor includes the standard kernel, with broad hardware-driver support.
resource "proxmox_download_file" "debian13_cloud_image" {
  content_type = "import"
  datastore_id = proxmox_storage_directory.local.id
  node_name    = var.proxmox_node_name
  file_name    = "debian-13-generic-amd64.qcow2"
  url          = "https://ftp5.gwdg.de/pub/linux/debian/debian-cloud-image/cloud/trixie/latest/debian-13-generic-amd64.qcow2"
  # Bootstrap only: never re-download because `latest` moved on upstream.
  overwrite = false

  lifecycle {
    # An import cannot read the URL back; keep a state rebuild import-only.
    ignore_changes = [url]
  }
}

resource "proxmox_virtual_environment_file" "containers_cloud_init" {
  content_type = "snippets"
  datastore_id = proxmox_storage_directory.local.id
  node_name    = var.proxmox_node_name

  source_raw {
    data = file("${path.module}/cloud-init/debian13.yaml")

    file_name = "debian13.yaml"
  }

  lifecycle {
    # Bootstrap only (VM 200 ignores `initialization`), and an import cannot read
    # the content back. To change the snippet, plan with -replace on this resource.
    ignore_changes = [source_raw]
  }
}

resource "proxmox_virtual_environment_vm" "containers" {
  name        = "containers"
  description = "NixOS container services host. Booted once from the Debian cloud image, then installed with nixos-anywhere (homelab-gitops nixos/)."
  node_name   = var.proxmox_node_name
  vm_id       = 200
  tags        = ["containers", "nixos"]
  on_boot     = true
  started     = true

  startup {
    up_delay = 30
  }

  agent {
    enabled = true

    wait_for_ip {
      ipv4  = true
      cidrs = [local.network.lan_cidr]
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

  # UEFI for systemd-boot (nixos/hosts/containers/disko.nix). Secure Boot off:
  # no pre-enrolled keys, NixOS boots via the fallback EFI/BOOT/BOOTX64.EFI.
  bios    = "ovmf"
  machine = "q35"

  efi_disk {
    datastore_id      = proxmox_storage_zfspool.local_zfs.id
    file_format       = "raw"
    type              = "4m"
    pre_enrolled_keys = false
  }

  # One controller per disk, so each disk gets its own I/O thread.
  scsi_hardware = "virtio-scsi-single"
  boot_order    = ["scsi0"]

  disk {
    datastore_id = proxmox_storage_zfspool.local_zfs.id
    import_from  = proxmox_download_file.debian13_cloud_image.id
    interface    = "scsi0"
    size         = 40
    discard      = "on"
    ssd          = true
    iothread     = true
  }

  # App data disk, mounted at /srv by label "appdata" (nixos/modules/appdata.nix).
  # Formatted once by hand in Phase 3; disko never touches it. Sparse zvol
  # on local-zfs, so only used space counts. Grow later with a larger size.
  disk {
    datastore_id = proxmox_storage_zfspool.local_zfs.id
    interface    = "scsi1"
    file_format  = "raw"
    size         = 50
    discard      = "on"
    ssd          = true
    iothread     = true
  }

  initialization {
    datastore_id      = proxmox_storage_zfspool.local_zfs.id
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
    mac_address = local.network.containers_mac_address
  }

  hostpci {
    device  = "hostpci0"
    mapping = proxmox_hardware_mapping_pci.igpu.name
    pcie    = true
    rombar  = true
  }

  lifecycle {
    # Destroying or replacing the VM also deletes scsi1 (/srv/appdata).
    prevent_destroy = true
    # Bootstrap-only inputs: a newer Debian image or a snippet change must not
    # touch the VM after nixos-anywhere has replaced the OS on scsi0.
    ignore_changes = [disk[0].import_from, initialization]
  }
}

output "containers_ipv4" {
  description = "Containers VM guest-agent IPv4 address in the LAN CIDR, for nixos-anywhere and --target-host deploys."
  value = try(one([
    for address in flatten(proxmox_virtual_environment_vm.containers.ipv4_addresses) : address
    if cidrcontains(local.network.lan_cidr, address)
  ]), null)
}
