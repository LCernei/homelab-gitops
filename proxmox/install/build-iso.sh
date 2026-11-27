#!/usr/bin/env bash
# Build the unattended Proxmox VE installer ISO.
# Usage (from the repo root, inside the devenv shell):
#   proxmox/install/build-iso.sh <proxmox-ve.iso> [output-dir]
# Reads ../homelab-secrets/network.json (addresses, domain) and the root password hash from
# ../homelab-secrets/proxmox.yaml (SOPS). The rendered answer file and the ISO
# contain the password hash: they go to output-dir (default proxmox/install/build/,
# git-ignored) and must not be committed or shared.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
secrets="${HOMELAB_SECRETS:-${here}/../../../homelab-secrets}"
src_iso="${1:?usage: $0 <proxmox-ve.iso> [output-dir]}"
out="${2:-${here}/build}"

net="${secrets}/network.json"
prefix="$(jq -er '.lan_cidr | split("/")[1]' "${net}")"
pve_cidr="$(jq -er .pve_address "${net}")/${prefix}"
gateway="$(jq -er .gateway "${net}")"
dns="$(jq -er .dns_server "${net}")"
domain="$(jq -er .domain "${net}")"
hash="$(sops decrypt --extract '["root_password_hash"]' "${secrets}/proxmox.yaml")"

mkdir -p "${out}"
chmod 700 "${out}"
answer="${out}/answer.toml"
umask 077
# Values contain '/' and '$' (yescrypt hash): substitute with awk literals, not sed.
awk -v domain="${domain}" -v cidr="${pve_cidr}" -v gw="${gateway}" -v dns="${dns}" -v hash="${hash}" '
	function rep(s, k, v) { i = index(s, k); return i ? substr(s, 1, i - 1) v substr(s, i + length(k)) : s }
	{ $0 = rep($0, "@DOMAIN@", domain); $0 = rep($0, "@PVE_CIDR@", cidr); $0 = rep($0, "@GATEWAY@", gw)
	  $0 = rep($0, "@DNS_SERVER@", dns); $0 = rep($0, "@ROOT_PASSWORD_HASH@", hash); print }
' "${here}/answer.toml" >"${answer}"

if grep -v '^[[:space:]]*#' "${answer}" | grep -q '@[A-Z_]*@'; then
    echo "unfilled placeholder in ${answer}" >&2
    exit 1
fi

proxmox-auto-install-assistant validate-answer "${answer}"
proxmox-auto-install-assistant prepare-iso "${src_iso}" \
    --fetch-from iso \
    --answer-file "${answer}" \
    --on-first-boot "${here}/first-boot.sh" \
    --output "${out}/$(basename "${src_iso}" .iso)-auto.iso"
