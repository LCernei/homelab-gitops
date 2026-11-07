# TrueNAS OpenTofu/Terraform

This is an import-first configuration for the existing media datasets and NFS shares on TrueNAS SCALE 25.10.4. It uses the official `truenas/truenas` provider. Existing datasets and shares have `prevent_destroy` enabled.

## Before using it

- Create a TrueNAS API key for the provider and supply it as `TF_VAR_truenas_api_key`. Do not put the key in this repository or in a `.tfvars` file that could be committed.
- If the NAS certificate is self-signed, set `TF_VAR_truenas_insecure=true` for the local run, or configure a trusted CA instead.
- State and provider lock files belong to this workspace; `.terraform/` and state files are ignored by Git. Back up state securely after importing.

## Safe first run

Run `terraform init` and `terraform plan` from this directory. Review the plan carefully. It should import the four existing datasets and three NFS shares; it must not create, update, replace, or destroy any of them. If the plan proposes a remote change, stop and reconcile the HCL with the live settings before applying. Applying a clean import-only plan records the existing resources in local state.

The NFS allow-lists are currently empty, matching TrueNAS. Empty lists allow all clients that can reach the server. Restrict them only after confirming the stable IPs of the intended clients.

Backup datasets and snapshot schedules are not yet declared here. Add them after the NAS backup-share permissions and retention are decided.
