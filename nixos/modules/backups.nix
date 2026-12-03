# restic backup of /srv/appdata to the TrueNAS dataset data/backups/containers.
# Enabled in Phase 4; the password is restic/RESTIC_PASSWORD in homelab-secrets/containers.yaml.
# See docs/nixos-containers-plan.md.
{
  config,
  lib,
  network,
  ...
}:

let
  cfg = config.homelab.backups;
  repoMount = "/mnt/backups/containers";
in
{
  options.homelab.backups.enable = lib.mkEnableOption "restic backups of /srv/appdata";

  config = lib.mkIf cfg.enable {
    fileSystems.${repoMount} = {
      device = "${network.nas_address}:/mnt/data/backups/containers";
      fsType = "nfs";
      options = [
        "nfsvers=4.2"
        "_netdev"
        "x-systemd.automount"
        "x-systemd.mount-timeout=30s"
        "nofail"
      ];
    };

    sops.secrets."restic/RESTIC_PASSWORD" = { };

    services.restic.backups.appdata = {
      initialize = true;
      repository = "${repoMount}/restic";
      passwordFile = config.sops.secrets."restic/RESTIC_PASSWORD".path;
      paths = [ "/srv/appdata" ];
      exclude = [
        # Regenerable: Jellyfin cache and Trickplay images, CWA ingest (processed and removed).
        "/srv/appdata/jellyfin/cache"
        "/srv/appdata/jellyfin/config/data/trickplay"
        "/srv/appdata/cwa/ingest"
        # Live MongoDB files are not crash-consistent; Komodo's scheduled dumps in
        # /srv/appdata/komodo/backups are backed up instead.
        "/srv/appdata/komodo/mongo"
        # Live SQLite (WAL) files; the app writes a consistent copy to
        # /srv/appdata/driving/backup/app.db every day, which is backed up instead.
        "/srv/appdata/driving/app.db*"
      ];
      timerConfig = {
        OnCalendar = "03:30";
        Persistent = true;
        RandomizedDelaySec = "15m";
      };
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 5"
        "--keep-monthly 12"
      ];
    };

    # Never back up (or initialize a repository) onto bare local directories.
    systemd.services.restic-backups-appdata.unitConfig.RequiresMountsFor = [
      "/srv"
      repoMount
    ];
  };
}
