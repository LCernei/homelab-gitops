# App state on the dedicated data disk (scsi1), formatted once by hand:
#   mkfs.ext4 -L appdata /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1
# Not managed by disko, so reinstalls never touch it.
{ config, lib, ... }:

let
  cfg = config.homelab.appdata;
in
{
  options.homelab.appdata.directories = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          mode = lib.mkOption {
            type = lib.types.str;
            default = "0770";
          };
          owner = lib.mkOption {
            type = lib.types.str;
            default = "1000";
          };
          group = lib.mkOption {
            type = lib.types.str;
            default = "1000";
          };
        };
      }
    );
    default = { };
    description = "Directories under /srv to create (owner/mode enforced) once /srv is mounted.";
  };

  config = {
    # `nofail` keeps the host bootable (SSH reachable) without the disk; Docker and
    # Komodo stay down instead via RequiresMountsFor=/srv (docker.nix, below).
    fileSystems."/srv" = {
      device = "/dev/disk/by-label/appdata";
      fsType = "ext4";
      options = [
        "noatime"
        "nofail"
        "x-systemd.device-timeout=30s"
      ];
    };

    # Replaces the Compose `init-permissions` containers. Not systemd-tmpfiles: tmpfiles
    # also runs during activation and would create these on the root disk if /srv were
    # not mounted. This unit cannot start without the mount.
    systemd.services.appdata-dirs = {
      description = "Create app data directories on /srv";
      unitConfig.RequiresMountsFor = [ "/srv" ];
      before = [ "docker.service" ];
      requiredBy = [ "docker.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = lib.concatStringsSep "\n" (
        lib.mapAttrsToList (
          path: d: "install -d -m ${d.mode} -o ${d.owner} -g ${d.group} ${lib.escapeShellArg path}"
        ) cfg.directories
      );
    };

    homelab.appdata.directories = {
      "/srv/appdata" = {
        mode = "0755";
        owner = "root";
        group = "root";
      };
      "/srv/appdata/cwa/config" = { };
      "/srv/appdata/cwa/ingest" = { };
      "/srv/appdata/driving" = { };
      "/srv/appdata/jellyfin/config" = { };
      "/srv/appdata/jellyfin/cache" = { };
      "/srv/appdata/qbittorrent/config" = { };
      # MongoDB's entrypoint chowns its own data dirs to its image user.
      "/srv/appdata/komodo" = {
        mode = "0755";
        owner = "root";
        group = "root";
      };
      "/srv/appdata/komodo/mongo" = {
        mode = "0755";
        owner = "root";
        group = "root";
      };
      "/srv/appdata/komodo/keys" = {
        mode = "0700";
      };
      "/srv/appdata/komodo/backups" = { };
      # PERIPHERY_ROOT_DIRECTORY: repo clones and stack run directories (regenerable).
      "/srv/komodo" = {
        mode = "0755";
        owner = "root";
        group = "root";
      };
    };
  };
}
