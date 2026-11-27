# sops-nix: decrypts homelab-secrets/containers.yaml with the host age key, derived
# from the SSH host key (copied in at install from homelab-secrets/bootstrap.yaml).
# Each app gets a dotenv file for Compose `env_file`, rendered from the keys below.
#
# The env files live at /run/compose-env/<app>.env: symlinks into /run/secrets.d/<gen>.
# Komodo Periphery binds both directories at the same paths, so a rebuild (new
# generation) never leaves a stale bind (as a bind of /run/secrets itself would).
{
  config,
  lib,
  secrets,
  ...
}:

let
  # <app> = [ secret keys under `<app>:` in containers.yaml, written as KEY=value ].
  envFiles = {
    komodo = [
      "KOMODO_DATABASE_PASSWORD"
      "KOMODO_INIT_ADMIN_PASSWORD"
    ];
    cwa = [ "HARDCOVER_TOKEN" ];
    newt = [
      "PANGOLIN_ENDPOINT"
      "NEWT_ID"
      "NEWT_SECRET"
    ];
  };

  # Extra lines per app that reuse a secret under another variable name.
  aliases = {
    komodo.MONGO_INITDB_ROOT_PASSWORD = "KOMODO_DATABASE_PASSWORD";
  };

  ph = app: key: config.sops.placeholder."${app}/${key}";
in
{
  sops = {
    defaultSopsFile = "${secrets}/containers.yaml";
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    # Only the age identity from the SSH key; no GPG.
    gnupg.sshKeyPaths = [ ];

    secrets = lib.listToAttrs (
      lib.concatLists (
        lib.mapAttrsToList (app: keys: map (key: lib.nameValuePair "${app}/${key}" { }) keys) envFiles
      )
    );

    templates = lib.mapAttrs' (
      app: keys:
      lib.nameValuePair "${app}.env" {
        path = "/run/compose-env/${app}.env";
        mode = "0400";
        content = lib.concatLines (
          map (key: "${key}=${ph app key}") keys
          ++ lib.mapAttrsToList (var: key: "${var}=${ph app key}") (aliases.${app} or { })
        );
      }
    ) envFiles;
  };
}
