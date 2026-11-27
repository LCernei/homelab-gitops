# Proxmox guest: q35, host CPU, virtio-scsi-single, Intel iGPU passed through (hostpci0).
{ modulesPath, ... }:

{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  boot.initrd.availableKernelModules = [
    "ahci"
    "xhci_pci"
    "virtio_pci"
    "virtio_scsi"
    "sd_mod"
    "sr_mod"
  ];

  # UEFI only: the VM must use OVMF (`bios = "ovmf"` + an EFI disk in OpenTofu).
  # bootctl also installs the fallback EFI/BOOT/BOOTX64.EFI, so booting does not depend
  # on NVRAM entries; Secure Boot must be off (pre_enrolled_keys = false).
  boot.loader = {
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
      editor = false;
    };
    efi.canTouchEfiVariables = false;
  };

  services.qemuGuest.enable = true;

  # Intel iGPU (8086:46d4) for Jellyfin hardware transcoding. The i915 driver needs
  # GuC/HuC firmware; the userspace drivers come with the Jellyfin image.
  hardware.enableRedistributableFirmware = true;

  # Pin the device groups: Jellyfin's Compose `group_add` uses these numeric GIDs.
  # (Same values as NixOS's static ids; pinned here so a change fails evaluation.)
  users.groups.video.gid = 26;
  users.groups.render.gid = 303;

  nixpkgs.hostPlatform = "x86_64-linux";
}
