# Proxmox OpenTofu

Host configuration and guests of node `pve` after the [unattended install](../install/README.md). Targets the **reinstalled** host with fresh state. See the [reinstall plan](../../docs/proxmox-reinstall-plan.md). Provider: [bpg/proxmox](https://github.com/bpg/terraform-provider-proxmox) `~> 0.121.0`, mostly over the API.

| File | Manages |
|---|---|
| `host.tf` | APT repos (no-subscription on, enterprise PVE/Ceph off), datacenter options (`keyboard`), DNS, time zone, `vmbr0` on `enp3s0` |
| `access.tf` | `tofu@pve` user and its Administrator ACL on `/` (the token itself is unmanaged) |
| `storage.tf` | `local` (adds `snippets`, `import`) and `local-zfs` |
| `hardware_mappings.tf` | PCI mapping `iGPU` (VM 200) and USB mapping `haos-radio` (VM 201) |
| `haos_vm.tf` | HAOS VM 201 and the one-time HAOS image upload |
| `containers_vm.tf` | NixOS containers VM 200 (Debian cloud image as the nixos-anywhere bootstrap) |
| `network.tf` | Reads `homelab-secrets/network.json` (addresses, MACs) |

Import blocks only cover objects the installer or `first-boot.sh` creates (`vmbr0`, datacenter options, `local`, `local-zfs`, `tofu@pve` and its ACL). Everything else is created. Imports for the rest, used only after losing state, are in `state-recovery-imports.tf.example` (not loaded).

## Inputs

- `../../../homelab-secrets/network.json` (sibling checkout; override with `TF_VAR_private_network_file`). The API endpoint defaults to `https://<pve_address>:8006/`.
- `homelab-secrets/proxmox.yaml` (SOPS): `TF_VAR_proxmox_api_token` (`tofu@pve!tofu=<secret>`). Run OpenTofu through `sops exec-env` so secrets reach it only as environment variables:

  ```sh
  cd proxmox/tofu
  sops exec-env ../../../homelab-secrets/proxmox.yaml 'tofu plan -out=host.tfplan'
  ```

- SSH: the provider uploads the Cloud-Init snippet as `root` through the local SSH agent. The installer authorizes the laptop key.
- TLS: the reinstalled host has a new self-signed CA. Trust `/etc/pve/pve-root-ca.pem` on the laptop, or set `TF_VAR_proxmox_insecure=true` for the first runs only.

## After a reinstall

1. Start with no state in this directory (the old host's state was deleted on 2026-11-27). Never commit state.
2. `tofu init -lockfile=readonly`, `tofu validate`.
3. **Host first.** Plan only the host layer and review it:

   ```sh
   sops exec-env ../../../homelab-secrets/proxmox.yaml 'tofu plan -out=host.tfplan \
     -target=proxmox_network_linux_bridge.vmbr0 -target=proxmox_storage_directory.local \
     -target=proxmox_storage_zfspool.local_zfs -target=proxmox_virtual_environment_user.tofu \
     -target=proxmox_acl.tofu_admin -target=proxmox_apt_standard_repository.no_subscription \
     -target=proxmox_apt_repository.enterprise -target=proxmox_apt_repository.ceph_enterprise \
     -target=proxmox_virtual_environment_dns.node -target=proxmox_virtual_environment_time.node \
     -target=proxmox_hardware_mapping_pci.igpu -target=proxmox_hardware_mapping_usb.haos_radio \
     -target=proxmox_cluster_options.datacenter'
   ```

   Expect 6 imports and only additions or in-place updates of the imported objects (`local` gains `import`/`snippets`). Stop on any replacement, or on a change to the `vmbr0` address, gateway or ports: a wrong bridge setting cuts off the host. If an APT repository resource fails, check the real file paths with `ls /etc/apt/sources.list.d/` and fix `host.tf`. Then `tofu apply host.tfplan`.
4. **HAOS VM 201.** Download the HAOS image for KVM (`haos_ova-<version>.qcow2.xz`) from the [HAOS releases](https://github.com/home-assistant/operating-system/releases) and decompress it, for example `xz -dk haos_ova-<version>.qcow2.xz`. Set `TF_VAR_haos_image_path` to the `.qcow2`, then plan with `-target=proxmox_virtual_environment_vm.haos`. Expect two additions (image, VM). Apply, open `http://<haos-address>:8123`, and restore the latest backup from TrueNAS. Then unset `TF_VAR_haos_image_path`. The next plan removes only the uploaded image.
5. **Containers VM 200.** Plan the rest without `-target`. Review it, then follow [NixOS plan Phase 3](../../docs/nixos-containers-plan.md).
6. A final plan without `-target` must show no changes.

## Notifications

The provider has no notification resources, so [`../scripts/notifications.sh`](../scripts/notifications.sh) declares them: webhook target `telegram` (the TrueNAS bot and chat, read from `homelab-secrets/truenas.yaml`) and matcher `telegram-alerts` for severities notice, warning, error and unknown (`unknown` includes system mail for root, such as ZFS events). Info, mostly package-update notices, is not sent. The built-in `mail-to-root` and `default-matcher` stay. From the repository root, in the devenv shell:

```sh
proxmox/scripts/notifications.sh plan    # live vs desired, no secrets shown
proxmox/scripts/notifications.sh apply   # create or update
proxmox/scripts/notifications.sh test    # send a test message
```

After a reinstall, run `apply` once the host layer is applied. Telegram rejects messages over 4096 characters, so very long notifications may fail; `journalctl -u pve-notify-worker` on the host shows delivery errors.

## Rules

- Review every plan before applying it. `prevent_destroy` guards the bridge, storage, the `tofu@pve` user and ACL, and VM 201. It blocks replacements and deletions, not in-place updates.
- Plans contain addresses and MACs. Share only redacted summaries. Never commit `*.tfplan` or state.
- State loss: copy `state-recovery-imports.tf.example` to `state-recovery-imports.tf`, plan, review, apply, then delete the copy ([state recovery](../../docs/opentofu-state-recovery.md)). Tested in isolation on 2026-11-28 ([exercise](../../docs/opentofu-state-recovery.md#proxmox-exercise-2026-11-28)): 16 imports plus four provider-only updates.
- The Debian image and Cloud-Init snippet are bootstrap-only: they ignore later changes to their URL and content. To change the snippet for a new install, plan with `-replace=proxmox_virtual_environment_file.containers_cloud_init`.
