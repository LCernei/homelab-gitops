#!/bin/bash
# Proxmox first-boot hook (embedded in the ISO by build-iso.sh).
# Creates the OpenTofu API user and token, and reserves the iGPU for vfio-pci
# (files OpenTofu cannot manage). All other host settings come from
# proxmox/tofu. Idempotent; safe to run again by hand.
set -euo pipefail

# --- iGPU for VM 200 ---
# The host's i915 crashed in its probe on PVE 9.3 (kernel 7.0.14-30-pve,
# 2026-11-28) and kept the device, so the vfio-pci rebind at VM start hung in
# driver_attach. The host is headless: never load i915/xe, bind 8086:46d4 to
# vfio-pci early. Takes effect after the next reboot.
igpu_conf="/etc/modprobe.d/vfio-igpu.conf"
igpu_want="# homelab-gitops proxmox/install/first-boot.sh: iGPU reserved for VM 200.
blacklist i915
blacklist xe
options vfio-pci ids=8086:46d4"
if [[ "$(cat "${igpu_conf}" 2>/dev/null)" != "${igpu_want}" ]]; then
    printf '%s\n' "${igpu_want}" >"${igpu_conf}"
    printf '%s\n' vfio-pci >/etc/modules-load.d/vfio-pci.conf
    update-initramfs -u -k all
    echo "first-boot: iGPU bound to vfio-pci from the next boot; reboot the host."
fi

user="tofu@pve"
token="tofu"
out="/root/tofu-token.json"

pvesh get "/access/users/${user}" >/dev/null 2>&1 ||
    pveum user add "${user}" --comment "OpenTofu (homelab-gitops proxmox/tofu)"

# Administrator on /: OpenTofu manages users, ACLs, storage and network, so a
# narrower role would still need Permissions.Modify and Sys.Modify.
pveum acl modify / --users "${user}" --roles Administrator

# The secret is shown only at creation. Keep it root-only until it is copied
# into homelab-secrets/proxmox.yaml, then delete the file.
if ! pvesh get "/access/users/${user}/token/${token}" >/dev/null 2>&1; then
    umask 077
    pveum user token add "${user}" "${token}" --privsep 0 \
        --comment "OpenTofu API token" --output-format json >"${out}"
fi
