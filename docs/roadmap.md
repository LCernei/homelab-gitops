# Homelab roadmap

This is the intended direction, not a record of completed deployment. Confirm live state and check `TASKS.md` before making changes.

## Target architecture

```mermaid
flowchart TB
    subgraph LAN[Home network]
        clients[Phones and laptops]
        router[Router DHCP reservations<br/>fallback resolver]
        dns[Technitium DNS<br/>friendly local names]
        proxy[Local reverse proxy<br/>HTTPS and host routing]
        containers[NixOS containers VM]
        apps[Komodo · Jellyfin · CWA · qBittorrent · BentoPDF · Newt<br/>future Pocket ID / TrueCommand]
        ha[Home Assistant OS VM]
        pve[Proxmox VE]
        nas[TrueNAS<br/>NFS media and backups]

        router -->|DHCP: DNS server setting| clients
        clients -->|DNS queries| dns
        clients --> proxy
        proxy --> apps
        pve --> containers
        pve --> ha
        containers <-->|NFS media · restic backups| nas
        ha -->|weekly backups| nas
    end

    remote[Remote devices] --> pangolin[Pangolin remote access]
    pangolin --> newt[Newt connector on containers VM]
    newt --> apps
```

Technitium provides names; it does not route HTTP traffic. The reverse proxy routes web requests to services and can provide one HTTPS entry point. DHCP reservations keep the host addresses stable underneath DNS. Use `home.arpa` for a home-only DNS zone, or a subdomain of a domain you control with split DNS. Avoid using `.local` as a manually configured unicast DNS zone.

Keep the router or another independent resolver available while Technitium is hosted on the containers VM. Otherwise a VM restart or failure can remove DNS for the host and services needed to recover it. The Docker daemon waits for the NAS mounts, so a NAS outage currently prevents all containers—including Technitium—from starting. For stronger availability, put Technitium in a small PVE LXC that does not depend on NFS, or leave the router as a working DNS fallback. If hosted in this VM, configure the router and clients with a fallback that remains reachable.

Pangolin and Newt already provide the remote-access path for selected services. Add local DNS and a local reverse proxy for convenient in-home names; do not expose PVE or TrueNAS administration to the public internet. The local proxy can be Caddy for a simple file-based setup or Traefik for Docker-label-driven routing. Keep services' direct ports restricted once the proxy paths are verified.

## Identity and management

- **Pocket ID** is a candidate for passkey-based OIDC sign-in. It is not a SAML provider. If SAML or LDAP is a firm requirement, evaluate a broader identity provider such as Authentik before deploying one.
- **OIDC is not a universal front-door lock.** Prefer an application's native OIDC integration. Use an authentication proxy only for apps that need it, and preserve necessary mobile, API, webhook, and local recovery flows.
- **TrueCommand** is for TrueNAS monitoring and administration. Keep TrueNAS alerts enabled independently. The Docker service currently waits for NAS mounts before starting, so TrueCommand hosted on the containers VM would also be unavailable while those mounts are down. Treat it as a convenience dashboard unless it runs on a separate failure domain.
- **OpenTofu** describes Proxmox and TrueNAS resources. Keep its state safe and reconcile manual UI changes back into configuration. Avoid managing the same setting independently in TrueCommand and OpenTofu without a clear ownership rule.
- **Komodo** is a possible next step for Git-based Compose deployments. Test the Git deployment and recovery paths with a non-critical stack before migrating the live services.

## Roadmap stages

1. **Protect data:** configure and restore-test HAOS and container app-data backups; add bounded TrueNAS snapshots; decide whether a second copy is needed.
2. **Adopt Proxmox:** use the import-first config in [`proxmox/tofu`](../proxmox/tofu/README.md), review a read-only plan, then record the existing VMs in local state only after the plan is import-only.
3. **Build DNS naming:** reserve stable addresses for PVE, TrueNAS, and the containers VM; deploy Technitium; create local records; keep an independent resolver during the transition.
4. **Add local HTTPS routing:** deploy a local reverse proxy and route selected services by hostname. Keep admin surfaces LAN-only and check that app clients continue to work.
5. **Add TrueCommand:** use a pinned compatible release, persistent app data, and a backup for its data directory. Do not use it as the only NAS outage alert.
6. **Add identity:** choose Pocket ID or Authentik based on required protocols. Back up it first, then integrate one low-risk app and test break-glass recovery.
7. **Move to Git deployment:** add Compose validation in GitHub Actions; test Komodo with one non-critical stack; only then migrate the live stacks.
8. **Expand IaC and recovery:** adopt additional approved PVE/TrueNAS resources, document host-level prerequisites, and test a full rebuild sequence.

## Git-to-Proxmox workflow

```mermaid
flowchart LR
    hcl[OpenTofu HCL in GitHub]
    laptop[OpenTofu on laptop]
    init[tofu init<br/>download provider]
    validate[tofu validate<br/>check syntax and schema]
    plan[tofu plan<br/>read PVE and show diff]
    review[Human reviews plan]
    apply[tofu apply<br/>record import or change PVE]
    state[Local OpenTofu state<br/>sensitive; not in Git]
    pve[Proxmox API]

    hcl --> laptop --> init --> validate --> plan
    plan -->|read-only API calls| pve
    plan --> review
    review -->|only after approval| apply
    apply --> pve
    apply --> state
```

`plan` is the right next step after writing the HCL: it checks provider behavior, API access, and differences from live state without changing PVE. Run `fmt` and `validate` first for local formatting and schema checks. A plan cannot prove that a future rebuild will succeed. An import block only becomes state after a reviewed `apply`; later applies can mutate live resources.

## Reference documentation

- [RFC 8375: the `home.arpa` domain](https://www.rfc-editor.org/rfc/rfc8375.html)
- [Technitium DNS Server](https://technitium.com/dns/)
- [Pangolin: how Pangolin works](https://docs.pangolin.net/about/how-pangolin-works)
- [Pocket ID overview](https://pocket-id.org/docs/introduction) and [reverse proxy setup](https://pocket-id.org/docs/setup/reverse-proxy)
- [Authentik provider types](https://docs.goauthentik.io/add-secure-apps/providers)
- [TrueCommand container installation](https://www.truenas.com/docs/truecommand/3.0/tcgettingstarted/install/installtcdocker/)
- [Komodo introduction](https://komo.do/docs/intro)
