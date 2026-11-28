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

  # Periphery bind-mounts the socket file. systemd owns /run/docker.sock, so a dockerd
  # restart keeps it, but a docker.socket restart creates a new inode while Periphery
  # (kept running by live-restore) still holds the old one. Restart Periphery only then.
  systemd.services.komodo-periphery-reconnect = {
    description = "Restart Komodo Periphery if its Docker socket bind is stale";
    wantedBy = [ "docker.socket" ];
    partOf = [ "docker.socket" ];
    after = [
      "docker.socket"
      "docker.service"
      "komodo.service"
    ];
    requires = [ "docker.service" ];
    path = [ docker ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      if [ "$(docker container inspect --format '{{.State.Running}}' komodo-periphery 2>/dev/null)" != true ]; then
        exit 0
      fi
      host=$(stat --format %i /run/docker.sock)
      inner=$(docker exec komodo-periphery stat --format %i /var/run/docker.sock 2>/dev/null || true)
      if [ "$inner" != "$host" ]; then
        echo "Periphery socket inode '$inner' differs from host '$host'; restarting komodo-periphery"
        docker restart komodo-periphery
      fi
    '';
  };
}
