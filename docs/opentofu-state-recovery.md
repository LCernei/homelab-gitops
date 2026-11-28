# Recover lost OpenTofu state

The chosen policy is to rebuild lost state from surviving live resources rather than maintain external state backups. Preserve normal local state, keep it private and ignored by Git, and do not delete it to rehearse recovery against production.

The import blocks at the top of the [TrueNAS resource files](../truenas/tofu/) are the source for its resource addresses and import IDs; they are skipped for resources already tracked in state. Proxmox keeps retained imports only for what the installer creates (`vmbr0`, `local`, `local-zfs`, `tofu@pve` and its ACL). Everything else (VMs, mappings, APT repositories, DNS, time, bootstrap files) is in [`proxmox/tofu/state-recovery-imports.tf.example`](../proxmox/tofu/state-recovery-imports.tf.example), which OpenTofu does not load: after a reinstall those objects do not exist yet, and an import of a missing object fails the plan.

## Recovery checklist

1. Clone the intended Git revision and recover provider credentials securely. The TrueNAS API key and the private `truenas_alert_attributes` input are in `homelab-secrets/truenas.yaml`; see [TrueNAS coverage and private inputs](truenas-tofu-coverage.md#private-inputs). Follow the [Proxmox setup](../proxmox/tofu/README.md) and [TrueNAS setup](../truenas/tofu/README.md). Keep secrets out of command arguments and Git.
2. Verify the checked-in import IDs against the live systems, especially TrueNAS numeric NFS share IDs. Correct changed IDs before planning. For Proxmox, copy `state-recovery-imports.tf.example` to `state-recovery-imports.tf` (delete the copy after the apply). Proxmox runs need `TF_VAR_proxmox_insecure=true` unless the host CA is trusted.
3. From the repository root, initialize with the committed provider versions and save recovery plans:

   ```sh
   tofu -chdir=proxmox/tofu init -lockfile=readonly
   tofu -chdir=truenas/tofu init -lockfile=readonly
   tofu -chdir=proxmox/tofu plan -out=state-recovery.tfplan
   tofu -chdir=truenas/tofu plan -out=state-recovery.tfplan
   ```

4. Review each exact plan. Pure state recovery should import existing objects with **zero remote additions, updates, replacements, or destructions**. If the plan includes infrastructure changes, stop and reconcile them first. One known exception: the Proxmox plan shows four in-place updates that only fill provider-side settings an import cannot read (`wait_for_ip` on both VMs; upload timeouts, `overwrite` and `verify` on the two bootstrap files). Anything beyond those is a real change. Only apply after confirming import-only effects:

   ```sh
   tofu -chdir=proxmox/tofu apply state-recovery.tfplan
   tofu -chdir=truenas/tofu apply state-recovery.tfplan
   ```

Saved plans can contain sensitive values; keep them local and ignored. Import blocks do not prevent ordinary resource changes in the same apply, and `prevent_destroy` does not block in-place updates. Review later plans as usual.

## Limits

- Imports require surviving remote objects. They cannot recover deleted VMs, datasets, or application data. For an intentional new build, adjust the relevant import blocks in a separately reviewed creation change.
- Original image sources, file source metadata, and other creation-time inputs may not be recoverable. Review VM disk import settings, Cloud-Init differences, and bootstrap-file replacement proposals carefully; do not replace a running VM or its disk merely to reconcile new state.
- Credentials, private keys, and secrets unavailable from the live API still require separate recovery. Host secrets live encrypted in the private `homelab-secrets` repository (sops); the admin age key that decrypts them is backed up in Bitwarden (user-reported).

## TrueNAS exercise (2026-11-28)

Run in isolation: the committed `truenas/tofu` (`git archive HEAD`) in a temporary directory with no state, against the live NAS; the normal local state was not touched. It ran before `data/containers` was retired the same day, so it included that dataset's four imports; the current configuration has 51.

1. `tofu init -lockfile=readonly`, then `plan -out=state-recovery.tfplan` (with `TF_VAR_private_network_file` pointing at `homelab-secrets/network.json`, since the copy is not beside the secrets checkout): **55 to import, 0 to add, 0 to change, 0 to destroy**. Every checked-in import ID, including the NFS share IDs, matched.
2. Applied the saved plan into the temporary state: 55 imported, 0 added, 0 changed, 0 destroyed. Imports only read the NAS.
3. A fresh plan on the rebuilt state: no changes.
4. Compared with the normal state (`tofu show -json`): the same 57 addresses (55 resources and 2 data sources). The only value differences were the pool's live usage counters and `mode` stored as `0770` instead of `770` on three permission resources, which the provider treats as equal.

The temporary directory, its state and saved plan were deleted afterwards (they hold the Telegram attributes).

## Proxmox exercise (2026-11-28)

Same setup: committed `proxmox/tofu` in a temporary directory with no state, plus temporary import blocks for the 11 objects without retained ones. A drift check against the normal state came first: no resource changes (only the `containers_ipv4` output gained a value).

1. First plan: 16 to import, but also 2 replacements and 2 updates. Imports cannot read back the Debian image URL or the Cloud-Init snippet content, so both bootstrap files would have been replaced (VM 200 itself was safe: it ignores both inputs). The image also failed the `overwrite = true` size check, because Debian's rolling `latest` image has changed since the download.
2. Fix in `containers_vm.tf`: the image has `overwrite = false` and `ignore_changes = [url]`, the snippet `ignore_changes = [source_raw]`. Both are bootstrap-only, so nothing is lost; to change the snippet, plan with `-replace`. The import blocks became `state-recovery-imports.tf.example`.
3. Second plan: **16 to import, 0 to add, 4 to change, 0 to destroy**, the four being the provider-side settings listed in step 4 of the checklist.
4. Compared the imported values in the saved plan with the normal state: all 16 resources match except values the API cannot return (image URL, snippet content, HAOS's one-time `import_from`), the provider-side settings, and the host clock.

Not applied, even into the temporary state: an apply would send the four updates to the live host. The temporary directory and plan were deleted afterwards. On the normal state the fix planned one in-place change (`overwrite` true → false on the image, state only); applied 2026-11-28 (1 changed), and the next plan showed no changes. See [OpenTofu's import documentation](https://opentofu.org/docs/language/import/) for the declarative import behavior.
