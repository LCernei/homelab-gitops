# TrueNAS NFSv4.2 automounts. Paths and exports are unchanged from the Debian host.
# `required` mounts gate Docker (docker.nix): Docker stays down if one is missing,
# so containers never write into a bare local mountpoint directory.
{
  config,
  lib,
  network,
  ...
}:

let
  cfg = config.homelab.nasMounts;
in
{
  options.homelab.nasMounts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          export = lib.mkOption { type = lib.types.str; };
          required = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Docker requires this mount (RequiresMountsFor).";
          };
        };
      }
    );
    default = { };
    description = "NFS mounts from the NAS, keyed by local path.";
  };

  config = {
    boot.supportedFilesystems = [ "nfs" ];

    fileSystems = lib.mapAttrs (_path: m: {
      device = "${network.nas_address}:${m.export}";
      fsType = "nfs";
      options = [
        "nfsvers=4.2"
        "_netdev"
        "x-systemd.automount"
        "x-systemd.idle-timeout=0"
        "x-systemd.mount-timeout=30s"
        "nofail"
      ];
    }) cfg;

    homelab.nasMounts = {
      "/mnt/data/media/movies".export = "/mnt/data/media/movies";
      "/mnt/data/media/books".export = "/mnt/data/media/books";
      "/mnt/data/media/documents".export = "/mnt/data/media/documents";
      # Old config mirror: only a restore source during migration (Phase 3), so not
      # required. Remove once restic backups are tested (Phase 5).
      "/mnt/data/containers" = {
        export = "/mnt/data/containers";
        required = false;
      };
    };
  };
}
