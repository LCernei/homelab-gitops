# Komodo bootstrap and shared repository layout

The user confirmed the standalone bootstrap, shared Repo, and app Stack deployments are working on Debian VM 200 (2026-11-14). Post-migration NAS mirrors and Komodo database backup/restore remain unverified. MongoDB was reinitialized with user approval after checksum errors in the old copies; no Komodo data needed preserving. This was a fresh initialization, not a successful database restore.

```text
/home/debian/
├── bootstrap/
│   ├── komodo/
│   │   ├── compose.yaml
│   │   ├── .env.example
│   │   ├── .env             # Generated from controller-side Ansible Vault
│   │   ├── keys/
│   │   ├── mongo/
│   │   └── backups/         # Existing Komodo database dumps
│   └── dockge/             # Definition copied; runtime data only if used
│       ├── compose.yaml
│       └── data/
├── homelab-gitops/          # Shared checkout at the original location
│   ├── ansible/
│   ├── proxmox/
│   ├── truenas/
│   ├── bootstrap/          # Tracked manager definitions, not live runtime data
│   │   ├── komodo/
│   │   └── dockge/         # Retained reference
│   └── containers/
│       ├── cwa/            # compose.yaml, config/, ingest/
│       ├── jellyfin/       # compose.yaml, config/, cache/
│       ├── qbittorrent/    # compose.yaml, config/
│       └── newt/           # compose.yaml, generated .env
└── homelab-gitops.bak/      # Optional previous checkout during migration
```

The laptop/Ansible controller keeps its own repository checkout, encrypted Vault, and private OpenTofu state. The VM does not need a manually cloned repository to bootstrap Komodo. Its later Komodo-managed checkout contains the whole repository, but only explicitly configured app Stacks are deployed.

## Paths and responsibilities

The defaults live in [`ansible/vars/containers.yml`](../ansible/vars/containers.yml):

| Variable | Default on the VM |
|---|---|
| `containers_bootstrap_path` | `/home/debian/bootstrap` |
| `containers_repo_path` | `/home/debian/homelab-gitops` |

Periphery uses `/home/debian/bootstrap/komodo` as its root, keeping its runtime files with the bootstrap. It mounts that root and the checkout parent `/home/debian` at identical host/container paths. This gives Periphery access to the home directory, including the checkout and any migration backup there. The parent mount is necessary: Komodo's Clone action removes and recreates the checkout directory, which cannot itself be a bind mountpoint. The parent must already exist before starting Periphery. Compose provides the default runtime and checkout-parent paths. Ansible writes `.env` directly from the matching Vault mapping, using the same task as application Stacks. Ansible does not create, clone, or replace the checkout; Komodo alone manages it.

Komodo's bootstrap copy remains separate from its managed checkout. To update it later, rerun the bootstrap playbook from an updated controller checkout, review the Compose diff, then manually recreate the affected Komodo services. Ansible does not deploy or restart them.

`PERIPHERY_REPO_DIR` now points to `/home/debian`, matching the checkout parent. The old `/home/debian/komodo/repos` directory is no longer created or used by this setup. After updating and recreating Periphery, remove it only if empty with `rmdir /home/debian/komodo/repos`; a non-empty directory needs inspection before removal. Ansible does not delete it or move its contents.

## Fresh VM sequence

Run Ansible from the controller checkout. These examples use fish, matching the existing host instructions:

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-host.yml
ansible-playbook -i "$containers_ip," ansible/containers-bootstrap.yml --ask-vault-pass
```

The bootstrap playbook copies manager Compose definitions and environment examples from the controller's `bootstrap/` folder into `/home/debian/bootstrap/` (including Dockge), writes `.env` using `containers_secrets.komodo` from the controller Vault. It does not clone Git, start containers, or move application data. MongoDB's image and the Compose init service prepare runtime ownership when started.

After restoring any existing Komodo data, on the VM:

```sh
cd /home/debian/bootstrap/komodo
docker compose up --exit-code-from init-permissions init-permissions
docker compose up -d
```

Log into `http://<containers-ip>:9120` and confirm Server `containers` is connected.

## One shared Repo in Komodo

Add a Git provider account for `github.com` using a private, read-only token limited to this repository. Add one Repo resource:

| Setting | Value |
|---|---|
| Name | `homelab-gitops` |
| Server | `containers` |
| Git provider | `github.com` |
| Repository | `LCernei/homelab-gitops` |
| Branch | `master` (current repository branch; verify if renamed) |
| Path | `/home/debian/homelab-gitops` |

Use the explicit absolute Path so there is no ambiguity about the resulting checkout. Use Clone only after the old checkout is safely renamed or when the destination is absent: Clone deletes the target directory before recreating it. Then verify the path exists on the VM. Use Pull for subsequent Git updates. Keep automatic deployment off until migration is verified. Do not delete/reclone this checkout once it contains app data; do not run `git clean -fdx`. Ignored runtime folders are not recoverable from Git.

Once the clone exists, run from the controller:

```fish
ansible-playbook -i "$containers_ip," ansible/containers-apps.yml --ask-vault-pass
```

This prepares the shared `ingress` network and app `.env` files in the new checkout. It scans only `containers/`; Komodo and Dockge definitions live under repository `bootstrap/` and are outside app discovery. Komodo runtime and secrets stay in `/home/debian/bootstrap/komodo/`. The existing Vault mapping names (`komodo`, `newt`, and future app names) remain unchanged.

## App Stack settings

For each app Stack, select Server `containers`, link the existing Repo `homelab-gitops`, and choose:

| Stack | Run directory within the linked repository | Compose file | Project name | Ignore services |
|---|---|---|---|---|
| `cwa` | `containers/cwa` | `compose.yaml` | `cwa` | `init-permissions` |
| `jellyfin` | `containers/jellyfin` | `compose.yaml` | `jellyfin` | `init-permissions` |
| `qbittorrent` | `containers/qbittorrent` | `compose.yaml` | `qbittorrent` | `init-permissions` |
| `newt` | `containers/newt` | `compose.yaml` | Match the existing Compose project | None |
| `trek` | `containers/trek` | `compose.yaml` | `trek` | `init-permissions` |

Keep the Stack's Environment field empty so Komodo does not replace Ansible's `.env`; leave the environment file path at `.env`. If using Additional Env Files, do not duplicate `.env` there. Repo-level Environment, On Clone, and On Pull hooks are not relied upon for secret delivery. Keep Reclone disabled and automatic image updates disabled initially. Do not add a second Git-managed Komodo Stack; its Compose file in the checkout is the bootstrap source.

Before deploying, prepare the local directories and restore/verify app configs. For CWA, Jellyfin, and qBittorrent, `docker compose run --rm init-permissions` from the new app directory prepares empty local paths without starting the app. CWA ingest remains local and intentionally excluded from backups. Leave existing media paths, ports, device mappings, networks, and Compose project names unchanged.

## Updating this repository layout

Manager sources moved from `containers/komodo` and `containers/dockge` to `bootstrap/komodo` and `bootstrap/dockge`. Pull this change through the existing Komodo Repo; do not Clone or Reclone. App Stack run directories stay unchanged. The live Komodo runtime is already `/home/debian/bootstrap/komodo`, so this repository move requires no data migration or restart. Future bootstrap updates use the controller-side `containers-bootstrap.yml` playbook, which now reads the controller's whole `bootstrap/` definition tree. Dockge remains an optional reference; if used separately, keep its Compose and local `data/` together, for example under `/home/debian/bootstrap/dockge`. Do not deploy either manager from the shared app checkout.

## Migrating the existing VM

The user performs all data migration. If already using the previous `/home/debian/komodo/bootstrap` layout, move its stopped MongoDB data, keys, and backups into `/home/debian/bootstrap/komodo` and regenerate `.env` with the bootstrap playbook so the Periphery root matches the new path. No playbook moves or deletes the old directory. The checkout stays at the original `/home/debian/homelab-gitops` path. To obtain a clean Komodo-managed clone there, stop the app stacks and Periphery, rename the old checkout to `/home/debian/homelab-gitops.bak`, then rerun the bootstrap playbook and recreate Periphery with the updated parent mount. Leave the replacement checkout path absent so Komodo can clone it. Do not rename a checkout while Periphery is using its bind mount: the existing mount can still point to the renamed old directory. Recreate Periphery from the updated bootstrap Compose before cloning, so its parent mount covers the intended location. Keep `.bak` until all data and deployments are verified. Stop the relevant services before copying live state. In particular, stop Komodo Core, Periphery, and MongoDB before moving Komodo's database and key material. Keep current Vault password values consistent with the existing MongoDB database; changing the initial password variable does not reset an initialized database.

| Old local data | New local data |
|---|---|
| `<old-checkout>/containers/komodo/keys/` | `/home/debian/bootstrap/komodo/keys/` |
| `<old-checkout>/containers/komodo/mongo/` | `/home/debian/bootstrap/komodo/mongo/` |
| `<old-checkout>/containers/komodo/backups/` | `/home/debian/bootstrap/komodo/backups/` |
| `/home/debian/homelab-gitops.bak/containers/<app>/config/` | `/home/debian/homelab-gitops/containers/<app>/config/` |
| CWA `ingest/`, Jellyfin `cache/`, optional Dockge `data/` | Beside the corresponding Compose file in the new checkout |

Regenerate Komodo's `.env` with the bootstrap playbook and other app `.env` files with the app playbook. Carry any intentional custom environment values into Vault rather than silently losing them. Existing NAS media and mirror destinations do not move. The retained Dockge reference now points to the new shared checkout; do not have Dockge and Komodo deploy the same project concurrently.

Start the migrated bootstrap only after its data and keys are verified. Clone the shared Repo, restore each app's data, deliver secrets, and then deploy one app at a time. Do not run the NAS mirror playbook until the new local sources contain the intended data: it performs exact mirrors and removes destination-only files. Keep the old checkout until migration and backups are verified; deleting it is outside these playbooks.

## Backup paths

The existing NAS destinations are unchanged. App config sources now come from the shared checkout, while optional Komodo keys come from `/home/debian/bootstrap/komodo/keys`. The source paths are explicit in `containers-backup.yml`; its rsync task uses those same inspected paths. The exact NAS mount guard and stop/copy/restart behavior remain in place.

Existing Komodo database dumps under `/home/debian/bootstrap/komodo/backups/` are now mirrored to `/mnt/data/containers/komodo/backups/`; optional Dockge data under `/home/debian/bootstrap/dockge/data/` is mirrored to `/mnt/data/containers/dockge/data/`. Missing optional folders are skipped, and destination-only files are deleted within copied folders. The playbook does not generate Komodo dumps: verify their existence and recovery separately. Raw MongoDB files and `.env` files remain excluded.

References: [Komodo Repo path](https://docs.rs/komodo_client/latest/komodo_client/entities/repo/struct.RepoConfig.html#structfield.path), [linked Repo](https://docs.rs/komodo_client/latest/komodo_client/entities/stack/struct.StackConfig.html#structfield.linked_repo), [environment-file behavior](https://docs.rs/komodo_client/latest/komodo_client/entities/stack/struct.StackConfig.html#structfield.environment).
