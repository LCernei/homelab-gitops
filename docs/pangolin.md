# Pangolin remote access

This page records a read-only inspection of the Pangolin host on 2026-11-14. Host addresses, public hostnames, and email addresses are omitted. Credentials and runtime state remain outside Git. The live Compose project is `/opt/pangolin` and is not currently managed from this repository.

## Observed deployment

The Compose project is named `pangolin` and has three services:

| Service | Image observed in Compose | Purpose and persistent paths |
|---|---|---|
| `pangolin` | `docker.io/fosrl/pangolin:1.27.1` | Application; `./config` mounted at `/app/config`; Compose health check queries the local API. |
| `gerbil` | `docker.io/fosrl/gerbil:1.6.0` | Tunnel and public entrypoint; uses `./config` for its generated key. Adds `NET_ADMIN` and `SYS_MODULE`. |
| `traefik` | `docker.io/traefik:v3.7.20` | HTTP routing and ACME; shares Gerbil's network namespace and reads `./config/traefik` plus `./config/letsencrypt`. |

The project defines bridge network `pangolin_frontend`. Gerbil publishes TCP 80/443 and UDP 443, plus UDP 51820 and 21820, on all host interfaces. Pangolin has a 2 GiB memory limit and 512 MiB reservation. The Compose restart policy is `unless-stopped`. At inspection, all three containers were running; this does not establish external reachability, health-check success, or tunnel operation.

Configuration uses a Pangolin dashboard hostname and a base domain; both are omitted here. Traefik routes dashboard, API, and WebSocket traffic to Pangolin on its internal ports, redirects HTTP to HTTPS, and requests certificates from Let's Encrypt. It also loads the Badger plugin. The application uses SQLite at `config/db/db.sqlite`; GeoLite2 databases are stored in `config/`.

## Recovery scope

The live configuration and application state are in `/opt/pangolin/config`, alongside `/opt/pangolin/docker-compose.yml`. The directory also contains `privateConfig.yml`; its contents were not recorded. Preserve the entire directory as a protected backup, including SQLite, generated keys, and ACME state. Do not commit or paste `config/key`, `config/privateConfig.yml`, `config/letsencrypt/acme.json`, `config/db/db.sqlite`, or other secret-bearing files into Git or tickets. The tracked documentation intentionally records paths and non-secret settings only.

The Newt client on the containers VM reads `PANGOLIN_ENDPOINT`, `NEWT_ID` and `NEWT_SECRET` from the private `homelab-secrets` repository (sops-nix, `newt:` in `containers.yaml`); the admin age key that decrypts it is backed up in Bitwarden. NixOS renders them to `/run/compose-env/newt.env` (`nixos/modules/secrets.nix`).

## Declarative resources (blueprint)

Pangolin's resources for the containers VM's Newt site (`wooden-hoary-marmot`: cwa, jellyfin, BentoPDF) are defined in [`containers/newt/blueprint/blueprint.yaml`](../containers/newt/blueprint/blueprint.yaml). Newt reads it through `BLUEPRINT_FILE`, sends it at startup and whenever the file changes, and Pangolin creates or updates each resource by its key (the resource's niceId). Dashboard edits to these resources are overwritten on the next apply. Domains are written as `{{env.PANGOLIN_DOMAIN}}`, rendered from `homelab-secrets/network.json` into `newt.env`.

Status: merged 2026-11-28; Komodo deploys it with Newt. cwa and jellyfin were first exported with `docker exec pangolin pangctl export-blueprints` on the Pangolin host; BentoPDF (`pdf.<domain>`) is new. All three allow SSO role `Member`. The file then dropped fields equal to Pangolin's defaults and gave every target an HTTP health check (every 30 s, unhealthy after three failures; Jellyfin on `/health`). Newt runs the checks from the `ingress` network and accepts any 2xx after redirects. Not yet verified: that applying it leaves the resources unchanged, and whether removing an entry deletes the resource (undocumented). Home Assistant (`left-cheesmans-gerbil`) and Music Assistant (`lumpy-aztec-mouse`) are on other sites, probably Newt add-ons on HAOS (unconfirmed), and remain dashboard-managed. Roles, users, and identity providers can't be created by blueprints.

A change to only a health check reaches Newt on its next reconnect, not when the blueprint is applied: Pangolin pushes health checks to Newt only with targets that changed (`server/lib/blueprints/applyBlueprint.ts`), and Newt sends the blueprint after it has already received its config. Restart Newt once more after such a change.

## Updates

2026-11-28: Pangolin 1.26.0 → 1.27.1 and Traefik v3.7.19 → v3.7.20 (Pangolin's installer stays on Traefik v3.7.x); Gerbil 1.6.0 and Badger v1.8.0 were already current. Procedure: pull the new images, copy `docker-compose.yml` to `docker-compose.yml.pre-<version>`, edit the tags, `docker compose down`, back up with `umask 077; tar czf /root/pangolin-backup-<date>-pre-<version>.tgz -C /opt pangolin`, `docker compose up -d`. Pangolin migrates the database on start and can't be downgraded without the backup. After the update the database migrations completed, all three Newt sites reconnected, and the resources answered from outside with an SSO redirect (`/kobo/` reached CWA without SSO).

## Improvement ideas

These are review items, not changes made to the live stack:

- **SSH (high priority):** `PasswordAuthentication yes` and `PermitRootLogin yes`; the journal showed about 10,600 failed SSH logins in 24 hours (2026-11-28). Set `PasswordAuthentication no` and `PermitRootLogin prohibit-password` after confirming key login and the provider's console access.
- **No host firewall:** the nftables input hook has no filtering chain, and fail2ban is not running. Everything listening is reachable, including systemd-resolved's LLMNR on TCP/UDP 5355. Disable LLMNR (`LLMNR=no` in `resolved.conf`) and restrict the provider firewall to TCP 22, 80, 443 and UDP 443, 51820, 21820. A host firewall such as ufw does not cover Docker-published ports.
- **Pending OS updates:** a reboot is required, and Docker's own packages (docker-ce, compose plugin) are upgradable; unattended-upgrades is active but does not cover the Docker repository.
- **File permissions:** `config.yml` (holds the server secret), `key` and `db/db.sqlite` are mode 644; `acme.json` is 600. Make `config/` 700 and those files 600.
- **Not in Git:** the Compose file and non-secret config could be tracked here, with `config.yml`'s secret supplied separately.
- Review `api.insecure: true` in Traefik. The Compose file does not publish port 8080 directly, but the setting enables Traefik's unauthenticated dashboard/API listener inside the shared Gerbil network namespace. Disable it or use a protected dashboard route if operationally needed.
- Review `serversTransport.insecureSkipVerify: true`. It disables certificate verification for TLS upstreams; remove it unless a documented backend requires that exception.
- Confirm whether Pangolin's `allow_raw_resources: true` is needed, and restrict it if not. Review signup and email-verification policy against the intended invitation model; those flags are present in the live config, but their effective values were not recorded here.
- Review the `SYS_MODULE` capability for Gerbil and drop any capability not required by the deployed version and tunnel mode. Keep the port mappings and network behavior unchanged until that is verified.
- Add a protected, tested backup/restore procedure for the SQLite database, key, ACME state, and configuration. Current container-config mirror procedures do not cover this host.
- Add monitoring for container health, certificate renewal, disk use, and tunnel reachability. The observed status command showed containers as running, not their health or end-to-end availability.
- Record the external firewall/provider rules and a recovery method for this host. The Compose port bindings listen on all interfaces; the upstream firewall policy was not inspected.

## Not verified

No SSH/service changes were made. This inspection did not check host firewall rules, provider firewall rules, Docker health details, backups, filesystem permissions, authentication policy effectiveness, certificate expiry, database consistency, or restore behavior.
