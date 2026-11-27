#!/bin/bash
# Proxmox first-boot hook (embedded in the ISO by build-iso.sh).
# Creates the OpenTofu API user and token, nothing else: all other host
# settings come from proxmox/tofu. Idempotent; safe to run again by hand.
set -euo pipefail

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
