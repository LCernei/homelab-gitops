# OS disk only (scsi0). The app data disk (scsi1, label "appdata") is deliberately
# NOT declared here, so a reinstall with nixos-anywhere never formats app data.
# See nixos/modules/appdata.nix.
{
  disko.devices.disk.os = {
    type = "disk";
    device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi0";
    content = {
      type = "gpt";
      partitions = {
        # systemd-boot keeps kernels/initrds here (configurationLimit in hardware.nix).
        esp = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            mountOptions = [ "noatime" ];
          };
        };
      };
    };
  };
}
