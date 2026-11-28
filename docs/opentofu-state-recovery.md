# Recover lost OpenTofu state

The chosen policy is to rebuild lost state from surviving live resources rather than maintain external state backups. Preserve normal local state, keep it private and ignored by Git, and do not delete it to rehearse recovery against production.

The import blocks at the top of the [Proxmox resource files](../proxmox/tofu/) and [TrueNAS resource files](../truenas/tofu/) are the source for resource addresses and import IDs. They are skipped for resources already tracked in state. File order is a reading convention; references determine dependencies.

## Recovery checklist

1. Clone the intended Git revision and recover provider credentials securely. The TrueNAS API key and the private `truenas_alert_attributes` input are in `homelab-secrets/truenas.yaml`; see [TrueNAS coverage and private inputs](truenas-tofu-coverage.md#private-inputs). Follow the [Proxmox setup](../proxmox/tofu/README.md) and [TrueNAS setup](../truenas/tofu/README.md). Keep secrets out of command arguments and Git.
2. Verify the checked-in import IDs against the live systems, especially TrueNAS numeric NFS share IDs. Correct changed IDs before planning.
3. From the repository root, initialize with the committed provider versions and save recovery plans:

   ```sh
   tofu -chdir=proxmox/tofu init -lockfile=readonly
   tofu -chdir=truenas/tofu init -lockfile=readonly
   tofu -chdir=proxmox/tofu plan -out=state-recovery.tfplan
   tofu -chdir=truenas/tofu plan -out=state-recovery.tfplan
   ```

4. Review each exact plan. Pure state recovery should import existing objects with **zero remote additions, updates, replacements, or destructions**. If the plan includes infrastructure changes, stop and reconcile them first. Only apply after confirming import-only effects:

   ```sh
   tofu -chdir=proxmox/tofu apply state-recovery.tfplan
   tofu -chdir=truenas/tofu apply state-recovery.tfplan
   ```

Saved plans can contain sensitive values; keep them local and ignored. Import blocks do not prevent ordinary resource changes in the same apply, and `prevent_destroy` does not block in-place updates. Review later plans as usual.

## Limits

- Imports require surviving remote objects. They cannot recover deleted VMs, datasets, or application data. For an intentional new build, adjust the relevant import blocks in a separately reviewed creation change.
- Original image sources, file source metadata, and other creation-time inputs may not be recoverable. Review VM disk import settings, Cloud-Init differences, and bootstrap-file replacement proposals carefully; do not replace a running VM or its disk merely to reconcile new state.
- Credentials, private keys, and secrets unavailable from the live API still require separate recovery. Host secrets live encrypted in the private `homelab-secrets` repository (sops); the admin age key that decrypts them is backed up in Bitwarden (user-reported).

The full state-loss recovery workflow has not been tested. The existing local state remains intact. See [OpenTofu's import documentation](https://opentofu.org/docs/language/import/) for the declarative import behavior.
