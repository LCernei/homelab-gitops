# homelab-gitops

Recovery and service definitions for the homelab. The repository is the intended source for tracked configuration, but the Compose files are currently reference copies and are not deployed from this checkout. PVE VM definitions and automated backup configuration are planned next.

Automation and coding agents should start with [AGENTS.md](AGENTS.md) and [the homelab inventory](docs/inventory.md).

## Layout

- `containers/` — Compose definitions for the selected services.
- `ansible/` — Debian host configuration, including the generated systemd dependency that guards container startup on NFS mounts.
- `docs/` — recovery notes, backup design, and outstanding tasks.
- `AGENTS.md` — repository-specific instructions and safe validation guidance for coding agents.
- `docs/inventory.md` — current hosts, services, storage dependencies, and source-of-truth status.
- `docs/hardware.md` — observed Proxmox and TrueNAS server models, memory, storage, and PCI devices.
- `docs/roadmap.md` — planned DNS, reverse-proxy, identity, TrueCommand, GitOps, and recovery direction.
- `proxmox/tofu/` — import-first OpenTofu definitions and first-run guide for existing Proxmox VMs.

Compose files are copied from the Debian VM and are not yet deployed from this checkout. Dockge remains in service while the CI/CD workflow is explored. Secrets and service data must stay outside Git.

See [TASKS.md](TASKS.md) for the current work list, [the roadmap](docs/roadmap.md), [the recovery guide](docs/recovery.md), and [the backup plan](docs/backups.md).
