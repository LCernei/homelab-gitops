# Docker Engine with the data-safety mount guard and the shared `ingress` network.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  requiredMounts = [
    "/srv"
  ]
  ++ lib.attrNames (lib.filterAttrs (_: m: m.required) config.homelab.nasMounts);
in
{
  virtualisation.docker = {
    enable = true;
    # Keep containers running across daemon restarts (e.g. a deploy that changes dockerd).
    daemon.settings = {
      live-restore = true;
      log-driver = "local";
      log-opts = {
        max-size = "10m";
        max-file = "3";
      };
    };
  };

  systemd.services.docker = {
    # Mount guard (replaces docker.service.d/10-nas-media.conf): dockerd does not start,
    # and stops, if the data disk or a required NFS mount is unavailable. With
    # live-restore, running containers survive a stop; their binds stay on the NFS mount.
    # Tested 2026-11-28 (docs/nixos-containers-plan.md, "Testing the mount guard").
    unitConfig.RequiresMountsFor = requiredMounts;
    # Root-squashed NFS: the daemon needs the homelab group for bind sources on the NAS.
    serviceConfig.SupplementaryGroups = [ "homelab" ];
  };

  # External bridge network shared by the app stacks (replaces the Ansible task).
  systemd.services.docker-network-ingress = {
    description = "Create the Docker ingress network";
    after = [ "docker.service" ];
    requires = [ "docker.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [ config.virtualisation.docker.package ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if driver=$(docker network inspect --format '{{.Driver}}' ingress 2>/dev/null); then
        if [ "$driver" != bridge ]; then
          echo "Docker network ingress exists with driver $driver, expected bridge" >&2
          exit 1
        fi
      else
        docker network create --driver bridge ingress
      fi
    '';
  };

  environment.systemPackages = [ pkgs.git ];
}
