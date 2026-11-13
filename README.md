# homelab-gitops

Infrastructure, service definitions, and recovery notes for the homelab. OpenTofu manages selected Proxmox and TrueNAS resources; Ansible configures the Debian container host, prepares a standalone Komodo bootstrap, delivers Compose secrets, and runs manual app-config backups. Komodo deploys app Stacks from one shared checkout; the user confirms the migrated apps work.

## Architecture

```mermaid
---
config:
  layout: dagre
  look: classic
  flowchart:
    curve: linear
    wrappingWidth: 260
    subGraphTitleMargin:
      top: 8
      bottom: 20
---
flowchart TB
    subgraph pve["<b>Proxmox VE</b> (OpenTofu)"]
        subgraph haos["HAOS VM 201"]
            ha["Home Assistant"]
        end
        subgraph debian["Debian VM 200 (Ansible)"]
            services["Compose services"]
            configs["Compose app configs"]
        end
    end

    subgraph nas["<b>TrueNAS</b> (OpenTofu)"]
        media["Media datasets"]
        mirrors["App config mirrors"]
        backups["HAOS backups"]
    end

    ha -->|Backups| backups
    services -->|NFS| media
    configs -->|Manual rsync| mirrors

    classDef default fill:transparent,stroke:#8b949e,stroke-width:1px
    style pve fill:transparent,stroke:#8b949e,stroke-width:1px
    style debian fill:transparent,stroke:#8b949e,stroke-width:1px
    style haos fill:transparent,stroke:#8b949e,stroke-width:1px
    style nas fill:transparent,stroke:#8b949e,stroke-width:1px
```

The diagram shows the defined layout. Manual app-config backup and restore have worked (user-reported). HAOS backup setup and a successful backup to TrueNAS are user-confirmed. HAOS automatic backups run weekly with three retained copies, plus occasional manual backups. HAOS recovery is accepted without restore testing (user decision); containers daily/14-day and books weekly/30-day snapshot tasks are created (local state); snapshot operation is user-confirmed (2026-11-13); see [the inventory](docs/inventory.md) for detailed status.

Automation and coding agents should start with [AGENTS.md](AGENTS.md) and [the homelab inventory](docs/inventory.md).

## Layout

- `bootstrap/` — Komodo bootstrap and the retained Dockge reference Compose definitions.
- `containers/` — Compose definitions for application Stacks.
- `ansible/` — Debian host configuration, NAS startup guard, Vault-backed Compose environment files, and manual rsync config mirrors.
- `docs/` — recovery notes, backup design, and outstanding tasks.
- `AGENTS.md` — repository-specific instructions and safe validation guidance for coding agents.
- `docs/inventory.md` — current hosts, services, storage dependencies, and source-of-truth status.
- `docs/hardware.md` — observed Proxmox and TrueNAS server models, memory, storage, and PCI devices.
- `docs/komodo-layout.md` — standalone bootstrap, shared repository checkout, Stack settings, and user-operated migration.
- `docs/roadmap.md` — planned DNS, reverse-proxy, identity, TrueCommand, GitOps, and recovery direction.
- `proxmox/tofu/` — Proxmox VM, bootstrap-file, and storage definitions, with retained import blocks.
- `truenas/tofu/` — TrueNAS dataset, permission, and NFS share definitions, with retained import blocks.

Compose definitions support manual deployment and recovery. Komodo-managed app deployment from the shared checkout is working (user-confirmed); automatic deployment on Git changes is not confirmed. Secrets, runtime service data, and OpenTofu state stay outside Git. Lost OpenTofu state is recovered by [re-importing surviving live resources](docs/opentofu-state-recovery.md).

See [TASKS.md](TASKS.md) for the current work list, [the roadmap](docs/roadmap.md), [the recovery guide](docs/recovery.md), and [the backup plan](docs/backups.md).
