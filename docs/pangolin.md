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

Pangolin's resources for the containers VM's Newt site (`wooden-hoary-marmot`: cwa, jellyfin, BentoPDF, Driving theory) are defined in [`containers/newt/blueprint/blueprint.yaml`](../containers/newt/blueprint/blueprint.yaml). Newt reads it through `BLUEPRINT_FILE`, sends it at startup and whenever the file changes, and Pangolin creates or updates each resource by its key (the resource's niceId). Dashboard edits to these resources are overwritten on the next apply. Domains are written as `{{env.PANGOLIN_DOMAIN}}`, rendered from `homelab-secrets/network.json` into `newt.env`.

Status: merged 2026-11-28; Komodo deploys it with Newt. cwa and jellyfin were first exported with `docker exec pangolin pangctl export-blueprints` on the Pangolin host; BentoPDF (`pdf.<domain>`) is new. All three allow SSO role `Member`. The file then dropped fields equal to Pangolin's defaults and gave every target an HTTP health check (every 30 s, unhealthy after three failures; Jellyfin on `/health`). Newt runs the checks from the `ingress` network and accepts any 2xx after redirects. Not yet verified: that applying it leaves the resources unchanged, and whether removing an entry deletes the resource (undocumented). Home Assistant (`left-cheesmans-gerbil`) and Music Assistant (`lumpy-aztec-mouse`) are on other sites, probably Newt add-ons on HAOS (unconfirmed), and remain dashboard-managed. Roles, users, and identity providers can't be created by blueprints.

A change to only a health check reaches Newt on its next reconnect, not when the blueprint is applied: Pangolin pushes health checks to Newt only with targets that changed (`server/lib/blueprints/applyBlueprint.ts`), and Newt sends the blueprint after it has already received its config. Restart Newt once more after such a change.

## Updates

2026-11-28: Pangolin 1.26.0 → 1.27.1 and Traefik v3.7.19 → v3.7.20 (Pangolin's installer stays on Traefik v3.7.x); Gerbil 1.6.0 and Badger v1.8.0 were already current. Procedure: pull the new images, copy `docker-compose.yml` to `docker-compose.yml.pre-<version>`, edit the tags, `docker compose down`, back up with `umask 077; tar czf /root/pangolin-backup-<date>-pre-<version>.tgz -C /opt pangolin`, `docker compose up -d`. Pangolin migrates the database on start and can't be downgraded without the backup. After the update the database migrations completed, all three Newt sites reconnected, and the resources answered from outside with an SSO redirect (`/kobo/` reached CWA without SSO).

## Hardening applied

2026-11-28, on the host (not tracked here):

- SSH keys only: `/etc/ssh/sshd_config.d/10-hardening.conf` sets `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `PermitRootLogin prohibit-password`. It sorts before cloud-init's `50-cloud-init.conf` (`PasswordAuthentication yes`); sshd keeps the first value. Before: password login for root, about 10,600 failed logins in 24 hours. Checked: key login works, password login is refused.
- LLMNR off: `/etc/systemd/resolved.conf.d/no-llmnr.conf` (`LLMNR=no`); nothing listens on 5355, DNS still resolves.
- `/opt/pangolin/config` and `config/db` are 700; `config.yml`, `key`, `privateConfig.yml`, `db.sqlite` and `acme.json` are 600. All three containers run as root, so they still read them; Pangolin stayed healthy.

- Also in `10-hardening.conf`: `X11Forwarding no`, `AllowTcpForwarding no`, `MaxAuthTries 3`.
- unattended-upgrades also installs Docker CE: `/etc/apt/apt.conf.d/52unattended-upgrades-docker` (`origin=Docker,archive=${distro_codename},label=Docker CE`; Docker's repository has no codename). Reboots stay manual.
- `/etc/docker/daemon.json`: `json-file` logs rotated at 10 MB × 3, `live-restore`, `no-new-privileges`. Containers were recreated so the log options apply; `NoNewPrivs: 1` checked in the Pangolin container.
- `config.yml`: `anonymous_usage: false`, `disable_user_create_org: true`.
- CrowdSec `v1.8.2` as service `crowdsec` in the Compose project, from Pangolin's installer templates (`install/config/crowdsec/` at 1.27.1) with these changes: no published metrics port, default ban-only profiles (no captcha), pinned image, and a bouncer that fails open (`updateMaxFailure: -1`, AppSec failure/unreachable don't block) and trusts no forwarded headers (Traefik is the edge; it sees real client IPs). Collections: `crowdsecurity/traefik`, `appsec-virtual-patching`, `appsec-generic-rules`. Traefik loads the bouncer plugin `v1.8.2` as middleware `crowdsec@file` on `websecure`, so it covers the dashboard and every resource; it writes a JSON access log to `config/traefik/logs/access.log` (rotated daily by `/etc/logrotate.d/traefik-access`, 7 days), which CrowdSec reads. The bouncer key is in `/opt/pangolin/.env` (`CROWDSEC_BOUNCER_KEY`, 600) and `dynamic_config.yml` (600). Pre-change copies: `*.pre-crowdsec` next to each edited file. The console enrollment error in CrowdSec's log is expected (not enrolled).

- GeoLite2 Country and ASN update weekly: `pangolin-geoip-update.timer` (Sundays 04:30 UTC, up to 30 min random delay) runs `/usr/local/sbin/pangolin-geoip-update`. It downloads from the mirror Pangolin's installer uses (`GitSquared/node-geolite2-redist`, no MaxMind account), checks each archive's SHA-256, replaces a database only if it changed, and then restarts the `pangolin` container, which reads them only at start (resources briefly fail auth during the restart). First run 2026-11-28: build of 2026-11-27, replacing June 2025 files; lookups checked.

### Country rules

Allowed: Europe (UN M.49 region 150) without Russia and Belarus, plus Turkey and Cyprus. cwa, jellyfin, BentoPDF and Driving theory get them from the blueprint. cwa blocks every other region first so its Kobo bypass is limited too. Home Assistant and Music Assistant are dashboard-managed; give them the same six rules: deny country RU, deny country BY, pass region 150, pass country TR, pass country CY, deny country ALL (priorities 1–6). The rules don't cover the Pangolin dashboard itself. The GeoLite2 databases update weekly (below).

## Email (SMTP)

Status: working since 2026-11-28. A test invite arrived with SPF, DKIM and DMARC passing, but Gmail put it in spam ("similar to messages that were identified as spam in the past"): probably the stock invite template, plus a `.top` sender with links to the base domain. Workaround: invitees mark it "Not spam", or get the invite link from the dashboard over another channel. Sending from the base domain might help partly; not done for now (user decision). Expected volume is about five mails a month (invites, password resets).

- **Provider:** SMTP2GO free plan. The account is registered to an address on the base domain that Porkbun forwards to the user's mailbox (Porkbun hosts DNS and forwarding; it can't send).
- **DNS (Porkbun):** SMTP2GO sender domain verified (DKIM, return-path and link CNAMEs). Root SPF stays Porkbun's (`include:_spf.porkbun.com`); SMTP2GO aligns through its return-path subdomain. Existing DMARC `p=quarantine`, reports to MXToolbox.
- **Checked:** a test with `swaks` (587, STARTTLS) sent directly to Gmail arrived in the inbox with SPF, DKIM (signed by the base domain) and DMARC all passing. A test to the forwarded address landed in spam: forwarding breaks SPF, and `p=quarantine` applies. Pangolin mails users directly, so this doesn't affect it. Use `--protect-prompt --hide-all` with swaks: its transcript otherwise shows the login in base64.
- **Applied `config.yml`** (keys from the [config reference](https://docs.pangolin.net/self-host/advanced/config-file), 1.27.1):

  ```yaml
  email:
    smtp_host: mail.smtp2go.com
    smtp_port: 587
    smtp_secure: false   # true only for 465 (implicit TLS)
    smtp_user: <smtp2go-user>
    no_reply: noreply@<base-domain>
  flags:
    require_email_verification: false  # kept off: sign-up is invite-only, and it would add a mail that may land in spam
  ```

  The sender is the SMTP2GO-verified domain, not Pangolin's base domain (user decision). The password is in `config/smtp_pass` (600, no trailing newline), read through `EMAIL_SMTP_PASS_FILE: /app/config/smtp_pass` in the `pangolin` service's `environment:`; it is not in `config.yml`. Pre-change copies: `config.yml.pre-smtp`, `docker-compose.yml.pre-smtp`. After `docker compose up -d pangolin` the container was healthy in about 15 s, migrations were a no-op, all three Newt sites reconnected, and the startup log showed no errors (Pangolin doesn't test SMTP at start). `smtp_secure: false` on 587 works (STARTTLS; the docs don't state it).

## Improvement ideas

These are review items, not changes made to the live stack:

- **Firewall:** the IONOS cloud firewall (dashboard) allows TCP 22, 80, 443 and UDP 51820 from anywhere (8080 and 8443 removed by the user, 2026-11-28); there is no host firewall. UDP 21820 (Pangolin client hole punching) and UDP 443 (HTTP/3) are not allowed: add 21820 if Pangolin clients should connect directly; HTTP/3 falls back to TCP.
- **Pending reboot** (user will do it). Docker was updated to 29.10.1 by the user.
- **Not in Git:** the Compose file and non-secret config could be tracked here, with `config.yml`'s secret supplied separately.
- Review `api.insecure: true` in Traefik. The Compose file does not publish port 8080 directly, but the setting enables Traefik's unauthenticated dashboard/API listener inside the shared Gerbil network namespace. Disable it or use a protected dashboard route if operationally needed.
- Review `serversTransport.insecureSkipVerify: true`. It disables certificate verification for TLS upstreams; remove it unless a documented backend requires that exception.
- Confirm whether Pangolin's `allow_raw_resources: true` is needed (no TCP/UDP resources exist), and restrict it if not.
- Review the `SYS_MODULE` capability for Gerbil and drop any capability not required by the deployed version and tunnel mode. Keep the port mappings and network behavior unchanged until that is verified.
- Add a protected, tested backup/restore procedure for the SQLite database, key, ACME state, and configuration. Current container-config mirror procedures do not cover this host.
- Add monitoring for container health, certificate renewal, disk use, and tunnel reachability. The observed status command showed containers as running, not their health or end-to-end availability.
- Record a recovery method for this host (rebuild from the backup tarball, DNS, IONOS firewall).

## Not verified

No SSH/service changes were made. This inspection did not check host firewall rules, provider firewall rules, Docker health details, backups, filesystem permissions, authentication policy effectiveness, certificate expiry, database consistency, or restore behavior.
