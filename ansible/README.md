# Ansible: Debian containers host

OpenTofu creates VM 200 and Cloud-Init provides the initial `debian` SSH account and QEMU guest agent. Ansible is the repeatable, re-runnable configuration layer for the guest operating system. It installs NFS and container runtime prerequisites, Debian's standard kernel (needed for the Intel `i915` driver, which is absent from the current cloud kernel), enforces UID/GID 1000 for the NAS-backed app data, configures the four NFS automounts, installs the service mount dependency before runtime packages, and enables the runtime and Compose. After the first run that installs the standard kernel, reboot the VM manually; the playbook does not reboot it automatically.

## Prerequisites

- Ansible Community 14.6.0 is already installed on the laptop, so no Ansible installation is needed. Check whether the pinned `ansible.posix` collection is available with `ansible-galaxy collection list ansible.posix`; install the repository version if needed with `ansible-galaxy collection install -r ansible/requirements.yml`.
- Create VM 200 with OpenTofu first. Cloud-Init installs and starts `qemu-guest-agent`; the `containers_ipv4` output selects the guest address in the configured LAN CIDR, not a loopback address.

From the repository root, run in fish:

```fish
set containers_ip (tofu -chdir=proxmox/tofu output -raw containers_ipv4)
ansible-playbook -i "$containers_ip," ansible/containers-host.yml
```

The trailing comma makes the address a one-host Ansible inventory. This avoids hardcoding the guest IP in an inventory file. On first SSH connection, review the host key prompt. The playbook uses the `debian` account and privilege escalation.

The playbook may be run again after changing tracked settings; Ansible brings the guest back to the declared state. It does not deploy Compose stacks or hold application secrets. Deploy those separately after checking NAS app-data freshness. Membership in the `docker` group grants root-equivalent access; this playbook adds `debian` to that group so the existing Compose workflow can run without `sudo`.
