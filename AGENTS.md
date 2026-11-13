# Instructions for coding agents

This repository documents and gradually automates a small home lab. Read this file and the linked context before changing infrastructure definitions.

## Start here

1. Read [the homelab inventory](docs/inventory.md) for current hosts, services, storage, and source-of-truth status.
2. Read [recovery](docs/recovery.md) and [backups](docs/backups.md) before changing recovery or storage behavior.
3. Check `TASKS.md` for decisions and prerequisites that are still open.
4. Inspect the relevant Compose, systemd, or OpenTofu files and their current Git status before editing.

## Repository rules

- Treat this repository as the intended source for tracked configuration. App Compose definitions under `containers/` are deployed through Komodo from the VM's shared checkout (user-confirmed). Manager definitions live under `bootstrap/`; Komodo is copied to a separate runtime directory by Ansible, while Dockge remains a reference.
- Preserve the existing service names, bind-mount paths, ports, network names, and device mappings unless the task explicitly changes them.
- Keep credentials, tokens, private keys, Home Assistant emergency keys, TrueNAS exports, application state, and OpenTofu state out of Git. Only commit examples with placeholder values.
- Do not infer that a planned item is already configured. Use `TASKS.md` and the inventory's status labels to distinguish observed, configured, planned, and unverified state.
- Prefer small, reviewable changes. Explain any effect on live services, data paths, access, or recovery before applying such a change.

## Safety for infrastructure work

- Do not SSH to hosts, run remote commands, apply OpenTofu/Terraform, restart services, or deploy Compose without explicit user authorization for that action. A request to edit repository files alone does not authorize operational changes on the hosts.
- Before proposing an apply, deployment, or restart, inspect the exact diff or plan and explain the expected impact. For OpenTofu/Terraform, require a reviewed plan; stop if existing resources would be changed, replaced, or destroyed unexpectedly.
- Treat NAS mount availability as a data-safety requirement. Do not remove or weaken the container host's mount dependency without an explicit, reviewed replacement that prevents writes into bare local mountpoint directories.
- Keep the existing `prevent_destroy` protections on imported TrueNAS datasets and NFS shares unless the user explicitly requests a lifecycle change.
- Never put secrets in command output, generated documentation, commit messages, or examples. Avoid printing environment files or secret-bearing state.

## Validation guidance

Run only the checks needed for the change, and do not apply or deploy as part of validation:

- Compose syntax: `docker compose -f containers/<service>/compose.yaml config --quiet` (or `bootstrap/<manager>/compose.yaml` for manager definitions). Review interpolation warnings; required secrets may be intentionally supplied only on the VM.
- OpenTofu formatting: `tofu fmt -check -recursive proxmox/tofu` and `tofu fmt -check -recursive truenas/tofu`.
- OpenTofu static validation: from the relevant module directory, run `tofu init -backend=false` if providers are available, then `tofu validate`. Initialization may require network access and does not change the remote system.
- For existing Proxmox or TrueNAS resources, review the plan before applying. Initial adoption should be import-only. Do not treat a clean syntax/validation check as proof that remote settings or backups are correct.

Report checks that were run and checks that could not be run. Do not claim an unverified remote state is healthy.
