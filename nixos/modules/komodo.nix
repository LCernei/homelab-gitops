# Bootstraps Komodo (Core, MongoDB, Periphery) from containers/komodo/compose.yaml in
# this flake. Komodo then deploys the app stacks from its own clone of this repository.
{ config, ... }:

let
  composeFile = ../../containers/komodo/compose.yaml;
  docker = config.virtualisation.docker.package;
in
{
  systemd.services.komodo = {
    description = "Komodo (Core, MongoDB, Periphery) via Docker Compose";
    after = [
      "docker.service"
      "docker-network-ingress.service"
      "appdata-dirs.service"
    ];
    # Env files in /run/compose-env are written by sops-nix during NixOS activation,
    # which runs before systemd starts services (no unit to order after).
    requires = [
      "docker.service"
      "appdata-dirs.service"
    ];
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = [ "/srv" ];
    # Re-run `up -d` when the Compose definition changes; Compose recreates only what changed.
    restartTriggers = [ composeFile ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      # Containers keep running when this unit stops (restart: unless-stopped).
      ExecStart = "${docker}/bin/docker compose --project-name komodo --file ${composeFile} --project-directory /srv/appdata/komodo up --detach --remove-orphans";
      TimeoutStartSec = "10min";
    };
  };
}
