# Proxmox OpenTofu: first adoption

This directory describes HAOS VM 201 and the repeatable OpenTofu/Cloud-Init definition for VM 200, whose target Proxmox name and guest hostname are `containers`. VM 200 and experimental template 9000 were destroyed on 2026-11-11; the user then reported recreating VM 200 from this definition. Template 9000 remains destroyed and should not be recreated by default. The user plans to recreate VM 200 again so the new name and hostname take effect.

The definitions were written from a read-only inspection of the live PVE config on 2026-11-06. The HCL passed `tofu validate`. On 2026-11-07, all three existing guests were imported into local OpenTofu state after reviewing the plan. The apply reported three imports, zero additions, three provider-only changes, and zero destructions. Proxmox host networking, storage definitions, the iGPU PCI mapping, USB mapping, BIOS/IOMMU settings, and VM backup jobs are documented or planned separately; they are not managed by these files.

These files do **not** download or run Proxmox Community Scripts. HAOS VM 201's PVE description and `community-script` tag indicate that a community helper was used to create it, but its exact script revision and selected options were not recorded. OpenTofu describes/adopts the resulting VM hardware. For a future rebuild, either create the VM with OpenTofu and install/restore HAOS, or use the helper script and then import/reconcile that VM; do not have both tools create/manage the same VM independently.

## What OpenTofu does

- The `.tf` files describe desired configuration.
- The provider uses the Proxmox API to read existing objects and calculate differences.
- `tofu plan` reads the configuration, state, and live PVE data and displays proposed actions. It does not change Proxmox.
- An `import` block tells OpenTofu which existing object should be associated with a resource. A plan can show the proposed import, but the import is not written to local state until an approved `tofu apply`.
- `tofu apply` can change Proxmox. Do not run it until the plan has been reviewed and is import-only, with no updates, replacements, starts, stops, or destroys.

Historical adoption note: the first goal was to record the three existing guests in local state without changing their live configuration. The HCL initially ignored descriptions and cloud-init settings. The current configuration declares HAOS VM 201 and VM 200 for container services. Both resources now use `containers` labels; the address migrations have been applied to local state.

## Set up API access

Check out the private `homelab-secrets` repository next to this one (`../homelab-secrets`). `network.tf` reads addresses and MACs from its `network.json`; the plan fails if the file is missing. Override the path with `TF_VAR_private_network_file`.

Create a dedicated Proxmox API user and token with the required permissions for the reviewed VM plan. Avoid using `root@pam` for routine API access. The provider is `bpg/proxmox`; its VM import identifier is `<node>/<vmid>`, and it primarily uses the API. Uploading the Cloud-Init snippet also uses SSH through the local agent as root; no private key is stored in Git. See the [provider documentation](https://github.com/bpg/terraform-provider-proxmox).

Set the variables in the shell on your laptop. Do not place the token in this directory, `terraform.tfvars`, or Git. The token value must be the complete `user@realm!token-id=secret` string; do not prepend `PVEAPIToken=`. Use the exact Proxmox user, realm, and token ID shown in **Datacenter → Permissions → API Tokens**. Proxmox displays the token secret only when it is created. Never paste it into chat, documentation, or shell history.

```sh
export TF_VAR_proxmox_endpoint="https://<pve-address>:8006/"
export TF_VAR_proxmox_api_token='opentofu@pve!readonly=PASTE_TOKEN_SECRET_HERE'
export TF_VAR_proxmox_node_name="gmktecpve"
```

If using PowerShell, use `$env:TF_VAR_proxmox_endpoint = "https://<pve-address>:8006/"` and set the other variables the same way with `$env:`. The endpoint can later use a Technitium DNS name once that DNS service exists.

For fish, set the non-secret values with `set -gx`. Read the full token interactively so it is not recorded as a literal in shell history:

```fish
set -gx TF_VAR_proxmox_endpoint "https://<pve-address>:8006/"
set -gx TF_VAR_proxmox_node_name "gmktecpve"
read --silent --prompt-str 'Full Proxmox API token (input hidden): ' proxmox_token
set --global --export TF_VAR_proxmox_api_token "$proxmox_token"
set --erase proxmox_token
```

The token user's permissions must allow read-only inventory and VM inspection. With privilege separation disabled, the token uses the permissions of its owning user; a read-only `PVEAuditor` assignment at `/` is the usual starting point. A `401` means Proxmox rejected the authentication token (check user, realm, token ID, and secret); a `403` means authentication succeeded but the account lacks permission. Verify the token without displaying it, and never paste a full authorization header into chat.

PVE often uses a self-signed certificate. Prefer configuring your laptop to trust the PVE certificate. Only if you cannot do that for the initial local test, set `TF_VAR_proxmox_insecure=true` in that shell; this disables certificate verification for the API connection.

Keep `proxmox_insecure` false after installing the public PVE cluster CA certificate in the laptop's trust store. Do not install or copy the private CA key. If using `insecure=true` temporarily, do not treat that as the final configuration.

## First plan

Run these commands from the repository root:

```sh
cd proxmox/tofu
tofu version
tofu init
tofu fmt -check
tofu validate
tofu plan
```

`tofu init` downloads the provider and creates `.terraform.lock.hcl`. Keep that lock file in Git so future runs use the same provider version. Initialization does not change PVE. `tofu validate` checks the configuration and provider schema, but it does not contact PVE or prove that the configuration matches the live VMs. `tofu plan` requires the API endpoint and token and performs the live comparison.

For the first plan, expect three imports. Stop and review before applying if the plan shows any resource update, replacement, VM start/stop, or destroy. `prevent_destroy` should block removals and replacements; it does not prevent in-place updates. The plan can expose sensitive VM/cloud-init details, so inspect it locally and redact secrets before sharing output.

### Current first-plan result

The 2026-11-07 plan reported `3 to import, 0 to add, 3 to change, 0 to destroy`. **Do not apply that saved plan.** The proposed changes were:

- Add the provider's `agent.wait_for_ip` setting to all three guests.
- Remove VM 200's existing `hostpci.rombar = true` setting because it was omitted from HCL.
- Remove VM 200's existing startup settings, including its 30-second startup delay, because the `startup` block was omitted from HCL.

The PCI ROM and startup settings on VM 200 are existing VM configuration and should be preserved unless deliberately changed. The HCL now explicitly records `rombar = true` and the existing 30-second startup delay (`up_delay = 30`); the provider's no-specific-order/default startup values are left unset. This avoids removing the PCI ROM setting or the delay before PVE starts the next guest during host startup. Removing that delay would not affect an already-running VM, but could change boot sequencing.

The remaining `wait_for_ip.disabled = true` setting is provider behavior, not a change to QEMU guest-agent enablement inside Proxmox. It tells the provider to skip guest-agent IP lookup; the provider then leaves its IP/interface address attributes empty. It is useful for avoiding wait timeouts, especially for the stopped template. Provider v0.120.0 notes that provider-only agent changes do not reboot VMs. See the [provider VM resource documentation](https://github.com/bpg/terraform-provider-proxmox/blob/main/docs/resources/virtual_environment_vm.md) and [v0.120.0 release notes](https://github.com/bpg/terraform-provider-proxmox/releases/tag/v0.120.0).

Run a fresh `tofu plan` after the HCL edits; the previous plan is stale. Review whether the only remaining differences are the three provider-only `wait_for_ip` settings. Do not apply if any Proxmox VM settings are still being changed. The plan output also contains local IP and MAC information; share only a redacted summary.

The follow-up plan on 2026-11-07 reported `3 to import, 0 to add, 3 to change, 0 to destroy`. The only remaining differences were the three `agent.wait_for_ip.disabled = true` provider settings; VM 200's PCI ROM and startup delay were no longer planned for change. This plan was reviewed and applied. The output reported three imports, three provider-only changes, and no additions or destructions. The reviewed plan contained no Proxmox VM configuration changes. The tradeoff is that OpenTofu's IP/interface address attributes are empty. The provider release notes state that provider-only agent changes do not reboot VMs.

The import created `terraform.tfstate` in this directory. It is ignored by Git, but is essential for future runs. A fresh plan on 2026-11-07 reported `No changes. Your infrastructure matches the configuration.` Keep local state private and do not commit it or any saved plan file. The user chooses to recover lost state by re-importing surviving live resources instead of keeping external state backups. See the [complete state recovery procedure](../../docs/opentofu-state-recovery.md), including bootstrap-file and VM creation-input limitations. This full recovery workflow has not been tested.

## Rebuild containers VM 200

The rebuild is declared in [`containers_vm.tf`](containers_vm.tf). It downloads Debian Trixie's rolling `latest` generic cloud image, uploads the minimal Cloud-Init file from [`cloud-init/debian13.yaml`](cloud-init/debian13.yaml), and creates VM 200 with the Proxmox name `containers`. Debian's generic image uses the standard kernel and retains Cloud-Init support; this provides the Intel `i915` driver required by the passed-through iGPU. Cloud-Init sets the guest hostname to `containers`, imports the public SSH keys published by GitHub user `LCernei`, and installs/enables the QEMU guest agent. The `containers_ipv4` output filters guest-agent addresses to the configured LAN CIDR, avoiding loopback addresses. Secrets and private keys are not embedded in the configuration.

The existing `local` directory storage is declared in [`storage.tf`](storage.tf) and adopted using an import block. Its observed content types are preserved, with `snippets` added; `create_subdirs` asks PVE to populate the standard storage directories, including `/var/lib/vz/snippets`. The current storage is local (`shared = false`) and has no node restriction (`nodes = []`); preserve both. The provider's API token needs permission to manage `/storage/local`. Review the plan to ensure it imports the existing storage and adds `snippets` without removing other content types, changing the path, or making `local` shared. The Cloud-Init upload explicitly depends on this storage resource so PVE enables the content type before the upload starts. The provider uses the API to download the image and the laptop's SSH agent to upload the snippet as root. Make sure the SSH key you use for PVE is loaded in the agent and authorized for root on that node. The GitHub SSH key import is separate: it supplies access from your laptop into the Debian guest.

The Debian image follows the [latest Trixie generic cloud-image mirror path](https://ftp5.gwdg.de/pub/linux/debian/debian-cloud-image/cloud/trixie/latest/debian-13-generic-amd64.qcow2). The user confirmed that PVE's `/nodes/gmktecpve/query-url-metadata` endpoint returned the expected filename, `application/octet-stream`, and size `418.50 MiB` for this URL. The provider checks for upstream size changes and overwrites the cached image artifact; an already-created VM disk is not updated. The module uses the current `proxmox_download_file` resource name and pins bpg/proxmox 0.121.0. The Cloud-Init snippet uses `proxmox_virtual_environment_file`, the provider's documented resource for snippet uploads.

Cloud-Init runs once per VM instance and handles only first-boot access and the guest agent. Repeatable operating-system configuration lives in [`ansible/containers-host.yml`](../../ansible/containers-host.yml). Ansible generates `/etc/systemd/system/docker.service.d/10-nas-media.conf` from the `truenas_nfs_mounts` variable, so the NFS mount list and startup guard use the same paths. Editing Cloud-Init does not, by itself, reconfigure an already booted VM. The planned hostname change requires replacing VM 200, so this VM intentionally has no `prevent_destroy` guard; review the plan for the expected replacement before applying. HAOS VM 201 retains its destroy protection.

On 2026-11-11, the first VM apply attempt failed while uploading the Cloud-Init snippet because `local` did not allow `snippets`. `storage.tf` now imports and updates the existing `local` storage, and the snippet upload depends on that update. The user reported the follow-up apply completed with `1 imported, 2 added, 1 changed, 0 destroyed`; VM 200 was created. The initial guest-IP output returned `127.0.0.1`, so the expression was changed to select an address in the configured LAN CIDR. The user then reported `<containers-address>`. The current output name is `containers_ipv4`. Ansible has been applied to the existing guest; rerun it after the planned VM recreation.

After import, ordinary plans compare the HCL and saved state with live PVE. A later apply can change Proxmox, so always review it first. This is why the first adoption is split into a plan and a separately reviewed import.

## Import and desired-state layout

Each resource file groups its retained `import` blocks at the top, above a `Desired state` comment divider. Imports are skipped for objects already tracked at their resource addresses. This supports reconstruction of lost local state through a reviewed import-only plan and apply; see the [state recovery procedure](../../docs/opentofu-state-recovery.md). The divider is a reading convention, not execution order. The same plan can also propose remote changes, so inspect it before applying. For intentional creation of an absent object, adjust its import block in the separately reviewed build change.
