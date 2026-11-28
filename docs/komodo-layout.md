# Komodo on the containers VM

NixOS manages the host and starts Komodo; Komodo deploys the app Stacks from this repository. In use since 2026-11-28 on VM 200 (`containers`).

## How it starts

`komodo.service` (`nixos/modules/komodo.nix`) runs `docker compose up --detach --remove-orphans` on [`containers/komodo/compose.yaml`](../containers/komodo/compose.yaml) from the flake, as project `komodo` with project directory `/srv/appdata/komodo`. It runs after Docker, the `ingress` network and the `appdata-dirs` unit, and requires `/srv`. A deploy that changes the Compose file re-runs it; Compose recreates only what changed. The unit has no `ExecStop`: stopping it leaves the containers running.

Do not create a Komodo Stack for `containers/komodo`: NixOS owns it.

| Container | Image | Role |
|---|---|---|
| `komodo-mongo` | `mongo:9.0.8` | Database |
| `komodo-core` | `ghcr.io/moghtech/komodo-core:2.3.4` | API and UI on port 9120; local login, user `admin`, registration off |
| `komodo-periphery` | `ghcr.io/moghtech/komodo-periphery:2.3.4` | Agent: clones repos, runs `docker compose` against the host daemon; connects to Core as Server `containers` |

Core and Periphery must stay on the same version (Renovate groups them). MongoDB major upgrades need a feature-compatibility step and are reviewed by hand.

## Paths

```text
/srv/appdata/komodo/
├── mongo/{data,configdb}   live database (not backed up; dumps are)
├── keys/                   Core and Periphery key pairs, generated on first start
└── backups/                Komodo's scheduled database dumps (backed up by restic)
/srv/komodo/                PERIPHERY_ROOT_DIRECTORY (regenerable)
└── stacks/<name>/          one clone of this repo per Stack
/run/compose-env/           komodo.env, komodo-core.config.toml, <app>.env (from sops)
```

Periphery binds `/srv/komodo` and `/run/compose-env` at the same paths inside the container, because it runs `docker compose` against the host daemon: Compose file and `env_file` paths must resolve identically inside and outside. App Compose files use absolute bind paths under `/srv/appdata/<app>`, which the host daemon resolves, so Periphery does not need to see `/srv/appdata`. Bind directories, not files: a replaced file behind a file bind stays invisible to a running container. Periphery's Docker socket is the one exception; see [recovery](recovery.md#mount-guard).

## Secrets

sops-nix decrypts `homelab-secrets/containers.yaml` with the host age key and renders one env file per app; the `composeEnv` activation step copies them as plain root-only files into `/run/compose-env/` (`nixos/modules/secrets.nix`). Compose reads them through `env_file` with absolute paths, so the Stacks set no Environment in Komodo. `komodo-core.config.toml` holds the GitHub account `LCernei` and its read-only token, used to clone this repository (not required since it became public on 2026-11-28).

To add or change a secret: edit `containers.yaml` in `homelab-secrets` with `sops`, add the key to the app's list in `secrets.nix` if it is new, push `homelab-secrets`, run `nix flake update secrets` here, and deploy NixOS. Then redeploy the app's Stack so Compose re-reads the file.

## Resource Sync

The app Stacks are declared in [`containers/komodo/resources.toml`](../containers/komodo/resources.toml). The sync itself exists only in the UI, because a sync cannot update its own configuration while it runs:

| Setting | Value |
|---|---|
| Name | `homelab-gitops` |
| Repository | `LCernei/homelab-gitops`, account `LCernei`, branch `master` |
| Resource path | `containers/komodo/resources.toml` |

Each Stack clones the repository itself into `/srv/komodo/stacks/<name>`. A shared linked Repo was tried first: parallel deploys re-cloned the same directory and failed at random.

| Stack | Run directory | Notes |
|---|---|---|
| `cwa` | `containers/cwa` | Joins `ingress` |
| `jellyfin` | `containers/jellyfin` | Joins `ingress`; maps `/dev/dri` with the `render` (303) and `video` (26) GIDs |
| `qbittorrent` | `containers/qbittorrent` | |
| `newt` | `containers/newt` | Joins `ingress`; tunnel to Pangolin |

## Changing apps

- **Update an image:** merge the Renovate PR (or edit the pin), then redeploy the Stack in Komodo. Automatic redeploy after a merge is not configured yet; how Komodo should pick up merges (polling, a scheduled Procedure, or a webhook through Pangolin) is an open question in the [NixOS plan](nixos-containers-plan.md#open-questions).
- **Add an app:** create `containers/<app>/compose.yaml` with absolute bind paths under `/srv/appdata/<app>` and pinned images; add its directories to `homelab.appdata.directories` (`nixos/modules/appdata.nix`), its secrets to `secrets.nix`, and any NAS mount to `nas-mounts.nix`; check whether restic needs an exclude; add a `[[stack]]` to `resources.toml`. Deploy NixOS first, then run the sync and deploy the Stack. Record the app in the [inventory](inventory.md) and its backup scope in [backups](backups.md).
- **Remove an app:** destroy the Stack in Komodo, then remove its folder, `resources.toml` entry and NixOS entries. App data under `/srv/appdata/<app>` is not deleted automatically.

The `km` CLI inside `komodo-core` needs a Komodo API key to deploy; none exists yet. Database backup and restore work without one (see [backups](backups.md#komodo-database)).
