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

It also holds a GHCR registry account `LCernei` (`komodo/GHCR_TOKEN`: a classic token with only `read:packages`; GHCR does not accept fine-grained tokens) for pulling private `ghcr.io` images. A Stack uses it with `registry_provider = "ghcr.io"` and `registry_account = "LCernei"` in `resources.toml`; Komodo logs in before `docker compose up`. A new or rotated token needs a NixOS deploy and `docker restart komodo-core`.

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
| `bentopdf` | `containers/bentopdf` | Joins `ingress`; stateless |
| `driving` | `containers/driving` | Joins `ingress`; private GHCR image, pulled with registry account `LCernei` |
| `newt` | `containers/newt` | Joins `ingress`; tunnel to Pangolin |

### Auto-sync

The Procedure `auto-sync`, declared in `resources.toml`, runs every 15 minutes (added 2026-11-28). Stage 1 runs the sync, which pulls `master` and applies `resources.toml`. Stage 2 runs `BatchDeployStackIfChanged` on all Stacks: each Stack is refreshed and only the services whose Compose files changed are redeployed. Merges that only touch docs, NixOS or OpenTofu deploy nothing. Komodo does not poll Git itself, and GitHub has no webhook (a webhook through Pangolin would have exposed Komodo's endpoint).

- A merge reaches the apps within about 15 minutes. To deploy sooner, run the Procedure (or the sync and the Stack) by hand.
- To stop automatic deploys, disable the Procedure's schedule in the UI. The next sync re-enables it unless `schedule_enabled` is changed in `resources.toml` too.
- The Procedure is busy while it runs, so a scheduled run cannot apply a change to the Procedure's own definition. The sync logs that error and applies everything else. After editing the Procedure, run the sync once by hand.
- Failures alert through Komodo's Alerters (`failure_alert`), and the scheduled runs themselves do not (`schedule_alert = false`). No Alerter is configured, so check the Procedure's run history in the UI after changes.

## Changing apps

- **Update an image:** merge the Renovate PR (or edit the pin). [Auto-sync](#auto-sync) redeploys the changed service within about 15 minutes.
- **Add an app:** create `containers/<app>/compose.yaml` with absolute bind paths under `/srv/appdata/<app>` and pinned images; add its directories to `homelab.appdata.directories` (`nixos/modules/appdata.nix`), its secrets to `secrets.nix`, and any NAS mount to `nas-mounts.nix`; check whether restic needs an exclude; add a `[[stack]]` to `resources.toml`. Deploy NixOS from the branch **before merging**: auto-sync deploys the new Stack within 15 minutes of the merge, and without its directories and env file Docker would create missing bind paths owned by root. Record the app in the [inventory](inventory.md) and its backup scope in [backups](backups.md).
- **Remove an app:** destroy the Stack in Komodo, then remove its folder, `resources.toml` entry and NixOS entries. App data under `/srv/appdata/<app>` is not deleted automatically.

## API key

The API key lives in `homelab-secrets/komodo.yaml` (`KOMODO_API_KEY`, `KOMODO_API_SECRET`; admin age key only; the VM does not need it). It belongs to the Komodo user it was created for and has that user's permissions. [`scripts/komodo-api`](../scripts/komodo-api) calls Core's API from the laptop, inside the devenv shell; it passes the key to `curl` on stdin, so it never shows up in the process list or in output:

```sh
scripts/komodo-api read ListProcedures
scripts/komodo-api execute RunSync '{"sync":"homelab-gitops"}'
scripts/komodo-api execute RunProcedure '{"procedure":"auto-sync"}'
```

Request types and parameters: [Komodo API reference](https://docs.rs/komodo_client/latest/komodo_client/api/index.html). The `km` CLI inside `komodo-core` is not configured with the key; database backup and restore work without one (see [backups](backups.md#komodo-database)).
