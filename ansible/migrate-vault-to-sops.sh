#!/usr/bin/env bash
# One-off (Phase 1 of docs/nixos-containers-plan.md): move the Ansible Vault app secrets
# into homelab-secrets/containers.yaml, encrypted with SOPS for the admin + containers
# host age keys (.sops.yaml there). TREK is dropped. Nothing is printed except key names.
# Run from the repo root in a real terminal (ansible-vault prompts for the password):
#   devenv shell -- bash ansible/migrate-vault-to-sops.sh
# Deleted together with ansible/ in Phase 5.
set -euo pipefail

vault_file=ansible/vault/containers-secrets.yml
secrets_repo=${SECRETS_REPO:-../homelab-secrets}
out="$secrets_repo/containers.yaml"

[ -f "$vault_file" ] || {
  echo "missing $vault_file" >&2
  exit 1
}
[ -f "$secrets_repo/.sops.yaml" ] || {
  echo "missing $secrets_repo/.sops.yaml" >&2
  exit 1
}
[ ! -e "$out" ] || {
  echo "$out already exists; edit it with: sops $out" >&2
  exit 1
}

tmp=$(mktemp -d /dev/shm/vault-migrate.XXXXXX)
chmod 700 "$tmp"
trap 'find "$tmp" -type f -exec shred -u {} +; rmdir "$tmp"' EXIT

ansible-vault view "$vault_file" >"$tmp/vault.yml"

# Keep the per-app mappings, drop TREK, force every value to a string.
yq '.containers_secrets | del(.trek) | (.. | select(tag != "!!map")) |= (. | tostring)' \
  "$tmp/vault.yml" >"$tmp/containers.yaml"

# Keys the NixOS config reads (nixos/modules/secrets.nix). Fail before encrypting if any is missing.
required=(
  komodo.KOMODO_DATABASE_PASSWORD
  komodo.KOMODO_INIT_ADMIN_PASSWORD
  cwa.HARDCOVER_TOKEN
  newt.PANGOLIN_ENDPOINT
  newt.NEWT_ID
  newt.NEWT_SECRET
)
for key in "${required[@]}"; do
  app=${key%%.*} var=${key#*.}
  if [ "$(app=$app var=$var yq '(.[env(app)] // {}) | has(env(var))' "$tmp/containers.yaml")" != true ]; then
    echo "missing key in Vault: $key" >&2
    exit 1
  fi
  # Env files are line-based: a value must not contain a newline.
  if [ "$(yq ".${key} | contains(\"\n\")" "$tmp/containers.yaml")" = true ]; then
    echo "value contains a newline: $key" >&2
    exit 1
  fi
done

(cd "$secrets_repo" && sops encrypt --filename-override containers.yaml "$tmp/containers.yaml") >"$out.tmp"
mv "$out.tmp" "$out"

echo "Wrote $out with keys:"
yq '.. | select(tag == "!!str" and (path | length) == 2) | path | join(".")' "$out" | grep -v '^sops\.' || true
