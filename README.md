# homelab-gitops

Infrastructure, service definitions, and recovery notes for the homelab. OpenTofu manages selected Proxmox and TrueNAS resources. The containers VM runs NixOS from this flake (`nixos/`), with secrets from the private `homelab-secrets` repository (sops-nix) and daily restic backups of app data to TrueNAS. NixOS starts Komodo, which deploys the app Stacks in `containers/`.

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
        subgraph debian["NixOS VM 200"]
            services["Compose services"]
            configs["Compose app configs"]
        end
    end

    subgraph nas["<b>TrueNAS</b> (OpenTofu)"]
        media["Media datasets"]
        mirrors["App data backups (restic)"]
        backups["HAOS backups"]
    end

    ha -->|Backups| backups
    services -->|NFS| media
    configs -->|restic| mirrors

    classDef default fill:transparent,stroke:#8b949e,stroke-width:1px
    style pve fill:transparent,stroke:#8b949e,stroke-width:1px
    style debian fill:transparent,stroke:#8b949e,stroke-width:1px
    style haos fill:transparent,stroke:#8b949e,stroke-width:1px
    style nas fill:transparent,stroke:#8b949e,stroke-width:1px
```

Tested restores: HAOS from its TrueNAS backup onto the recreated VM (2026-11-27), and app data and the Komodo database from restic (2026-11-28). See [backups](docs/backups.md) and [recovery](docs/recovery.md); the [inventory](docs/inventory.md) has the current layout.

Automation and coding agents should start with [AGENTS.md](AGENTS.md) and [the homelab inventory](docs/inventory.md).

## Layout

- `containers/` — Compose definitions for application Stacks, plus `komodo/` (started by NixOS, not a Stack).
- `nixos/` — NixOS configuration of the containers VM: Docker with the NAS mount guard, sops-nix secrets, Komodo bootstrap, restic backups.
- `docs/` — recovery notes, backup design, and outstanding tasks.
- `AGENTS.md` — repository-specific instructions and safe validation guidance for coding agents.
- `docs/inventory.md` — current hosts, services, storage dependencies, and source-of-truth status.
- `docs/hardware.md` — observed Proxmox and TrueNAS server models, memory, storage, and PCI devices.
- `docs/komodo-layout.md` — how NixOS starts Komodo, its paths and secrets, the Resource Sync, and adding or changing apps.
- `docs/roadmap.md` — planned DNS, reverse-proxy, identity, TrueCommand, GitOps, and recovery direction.
- `proxmox/install/`, `proxmox/tofu/` — unattended Proxmox install, host configuration, hardware mappings, and the HAOS and containers VMs.
- `truenas/tofu/` — TrueNAS dataset, permission, and NFS share definitions, with retained import blocks.

Komodo deploys the app Stacks from `master`; automatic redeploy after a merge is not configured yet. Secrets, runtime service data, and OpenTofu state stay outside Git. Lost OpenTofu state is recovered by [re-importing surviving live resources](docs/opentofu-state-recovery.md).

See [TASKS.md](TASKS.md) for the current work list, [the roadmap](docs/roadmap.md), [the recovery guide](docs/recovery.md), and [the backup plan](docs/backups.md).
