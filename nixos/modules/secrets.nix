# sops-nix: decrypts homelab-secrets/containers.yaml with the host age key, derived
# from the SSH host key (copied in at install from homelab-secrets/bootstrap.yaml).
# Each app gets a dotenv file for Compose `env_file`, rendered from the keys below.
#
# sops-nix renders the files to /run/secrets/rendered/, which is a symlink chain
# (/run/secrets -> /run/secrets.d/<generation>) that containers cannot follow. The
# composeEnv activation step copies them as plain files into /run/compose-env/, the one
# directory that Komodo Core and Periphery bind (at the same path) and Compose reads.
{
  config,
  lib,
  network,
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

  # Extra non-secret lines per app, from homelab-secrets network.json.
  plain = {
    # The blueprint's {{env.PANGOLIN_DOMAIN}} (containers/newt/blueprint/).
    newt.PANGOLIN_DOMAIN = network.domain;
  };

  ph = app: key: config.sops.placeholder."${app}/${key}";
  templateNames = lib.attrNames config.sops.templates;
in
{
  # Runs right after sops-nix renders the templates, on boot and on every switch.
  # Each file is replaced by rename, so a bind of the directory never sees a partial
  # file; files of removed templates are deleted.
  system.activationScripts.composeEnv = lib.stringAfter [ "setupSecrets" ] ''
    install -d -m 0755 -o root -g root /run/compose-env
    for f in ${lib.escapeShellArgs templateNames}; do
      install -m 0400 -o root -g root "/run/secrets/rendered/$f" "/run/compose-env/.$f.tmp"
      mv -f "/run/compose-env/.$f.tmp" "/run/compose-env/$f"
    done
    for f in /run/compose-env/*; do
      case " ${lib.concatStringsSep " " templateNames} " in
        *" $(basename "$f") "*) ;;
        *) rm -f "$f" ;;
      esac
    done
  '';

  sops = {
    defaultSopsFile = "${secrets}/containers.yaml";
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    # Only the age identity from the SSH key; no GPG.
    gnupg.sshKeyPaths = [ ];

    secrets =
      lib.listToAttrs (
        lib.concatLists (
          lib.mapAttrsToList (app: keys: map (key: lib.nameValuePair "${app}/${key}" { }) keys) envFiles
        )
      )
      // {
        # Fine-grained GitHub token, read-only Contents on homelab-gitops. Not required
        # since the repository is public (2026-11-28); kept. Not in komodo.env: MongoDB reads that file too.
        "komodo/GITHUB_TOKEN" = { };
        # Classic GitHub token (fine-grained ones don't work with GHCR), only
        # `read:packages`, for pulling private ghcr.io images. Stacks select it with
        # registry_provider = "ghcr.io", registry_account = "LCernei" (resources.toml).
        "komodo/GHCR_TOKEN" = { };
      };

    templates =
      lib.mapAttrs' (
        app: keys:
        lib.nameValuePair "${app}.env" {
          mode = "0400";
          content = lib.concatLines (
            map (key: "${key}=${ph app key}") keys
            ++ lib.mapAttrsToList (var: key: "${var}=${ph app key}") (aliases.${app} or { })
            ++ lib.mapAttrsToList (var: value: "${var}=${value}") (plain.${app} or { })
          );
        }
      ) envFiles
      // {
        # Komodo Core accepts git provider accounts only from a config file, not from
        # the environment; it loads this one through KOMODO_CONFIG_PATHS
        # (containers/komodo/compose.yaml). The name must match Core's default
        # `*config.*` keyword filter. A new token needs `docker restart komodo-core`:
        # the Compose file does not change, so komodo.service won't.
        "komodo-core.config.toml" = {
          mode = "0400";
          content = ''
            [[git_provider]]
            domain = "github.com"
            accounts = [{ username = "LCernei", token = "${ph "komodo" "GITHUB_TOKEN"}" }]

            [[image_registry]]
            domain = "ghcr.io"
            accounts = [{ username = "LCernei", token = "${ph "komodo" "GHCR_TOKEN"}" }]
          '';
        };
      };
  };
}
