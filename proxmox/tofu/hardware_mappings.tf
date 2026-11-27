# PCI resource mapping for the Intel iGPU, passed through to the containers VM.
# Captured read-only from /etc/pve/mapping/pci.cfg on gmktecpve (2026-11-27):
#   iGPU  map id=8086:46d4,iommugroup=0,node=gmktecpve,path=0000:00:02.0,subsystem-id=0301:02f3
# The old host needed no vfio module config. On the reinstalled host (PVE 9.3) i915
# crashes in its probe and the rebind at VM start hangs, so proxmox/install/first-boot.sh
# blacklists i915/xe and binds the iGPU to vfio-pci at boot.
#
# No import block: this definition targets the reinstalled host, where the
# mapping does not exist yet. Against the current host, import it first
# (or remove it there) to avoid a create conflict.
resource "proxmox_hardware_mapping_pci" "igpu" {
  name    = "iGPU"
  comment = "Intel Alder Lake-N iGPU for the containers VM (Jellyfin transcoding)"

  map = [
    {
      id           = "8086:46d4"
      iommu_group  = 0
      node         = var.proxmox_node_name
      path         = "0000:00:02.0"
      subsystem_id = "0301:02f3"
    },
  ]

  mediated_devices = false
}

# USB mapping for the HAOS radio dongle (1a86:55d4, WCH CH9102 USB serial), by device
# ID so it survives a port change. The old VM used a raw `usb0: host=1a86:55d4`, which
# only root@pam may set; a mapping works with the tofu@pve token.
resource "proxmox_hardware_mapping_usb" "haos_radio" {
  name    = "haos-radio"
  comment = "USB radio dongle for Home Assistant (VM 201)"

  map = [
    {
      id   = "1a86:55d4"
      node = var.proxmox_node_name
    },
  ]
}
