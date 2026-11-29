#!/usr/bin/env bash
# Declares the PVE notification setup that the bpg/proxmox provider can't manage
# (no notification resources as of 0.124): a Telegram webhook target and a matcher
# that routes notice and worse to it. The built-in mail-to-root target and
# default-matcher stay untouched.
#
#   proxmox/scripts/notifications.sh plan    # show live vs desired (default)
#   proxmox/scripts/notifications.sh apply   # create or update both objects
#   proxmox/scripts/notifications.sh test    # send a test message to the target
#
# Run from the devenv shell (sops, jq, curl). Uses the tofu@pve token from
# homelab-secrets/proxmox.yaml and the TrueNAS Telegram bot and chat from
# homelab-secrets/truenas.yaml, so both systems alert the same chat. Secrets reach
# curl only on stdin. TLS is verified against the host's CA: set PVE_CACERT to its
# path, or the script fetches /etc/pve/pve-root-ca.pem over SSH as root.
set -euo pipefail

mode=${1:-plan}
case $mode in plan | apply | test) ;; *)
    echo "usage: $0 [plan|apply|test]" >&2
    exit 2
    ;;
esac

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
secrets=${HOMELAB_SECRETS:-$repo/../homelab-secrets}
pve_address=$(jq -r .pve_address "$secrets/network.json")
api=https://$pve_address:8006/api2/json

target=telegram
matcher=telegram-alerts # targets and matchers share one name space
severities='["notice","warning","error","unknown"]'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cacert=${PVE_CACERT:-}
if [[ -z $cacert ]]; then
    cacert=$tmp/pve-root-ca.pem
    ssh -o BatchMode=yes "root@$pve_address" cat /etc/pve/pve-root-ca.pem >"$cacert"
fi

token=$(sops decrypt --extract '["TF_VAR_proxmox_api_token"]' "$secrets/proxmox.yaml")
printf 'Authorization: PVEAPIToken=%s\n' "$token" >"$tmp/auth"
unset token

# call METHOD PATH [json-body-on-stdin]
call() {
    local method=$1 path=$2
    shift 2
    curl --silent --show-error --fail-with-body --cacert "$cacert" \
        --header @"$tmp/auth" --request "$method" "$@" "$api$path"
}

b64() { printf '%s' "$1" | base64 -w0; }

# get PATH: the object's data, or null if it doesn't exist (or the call fails).
get() {
    local out
    if out=$(call GET "$1" 2>/dev/null); then jq -c .data <<<"$out"; else echo null; fi
}

# Live objects; secrets are not returned by the API.
live_target=$(get "/cluster/notifications/endpoints/webhook/$target")
live_matcher=$(get "/cluster/notifications/matchers/$matcher")

# Telegram Bot API sendMessage. Text is plain (no parse_mode), so titles and
# messages need only JSON escaping. Telegram rejects texts over 4096 characters.
url='https://api.telegram.org/bot{{ secrets.token }}/sendMessage'
body='{"chat_id": "{{ secrets.chat_id }}", "text": "[{{ severity }}] {{ escape title }}\n\n{{ escape message }}"}'

desired_target=$(jq -cn --arg url "$url" --arg body "$body" --arg ct "$(b64 application/json)" \
    '{method: "post", url: $url, header: ["name=Content-Type,value=\($ct)"], body: $body,
      comment: "Managed by proxmox/scripts/notifications.sh"}')
desired_matcher=$(jq -cn --arg t "$target" --argjson s "$severities" \
    '{target: [$t], "match-severity": $s, mode: "all",
      comment: "Managed by proxmox/scripts/notifications.sh"}')

if [[ $mode == plan ]]; then
    echo "== webhook target '$target'"
    echo "live:    $(jq -c 'if . == null then null else
        {method, url, header, body: (.body // "" | @base64d), comment, disable} end' <<<"$live_target" 2>/dev/null || echo "$live_target")"
    echo "desired: $desired_target (plus secrets token, chat_id)"
    echo "== matcher '$matcher'"
    echo "live:    $(jq -c 'if . == null then null else
        {target, "match-severity", mode, comment, disable} end' <<<"$live_matcher")"
    echo "desired: $desired_matcher"
    exit 0
fi

if [[ $mode == test ]]; then
    call POST "/cluster/notifications/targets/$target/test" >/dev/null
    echo "Test notification sent to '$target'."
    exit 0
fi

# apply
attrs=$(sops decrypt --extract '["TF_VAR_truenas_alert_attributes"]' "$secrets/truenas.yaml" |
    jq -c 'if type == "string" then fromjson else . end | .telegram
           | if type == "string" then fromjson else . end')
bot_token=$(jq -r .bot_token <<<"$attrs")
chat_id=$(jq -r '.chat_ids[0] | tostring' <<<"$attrs")
unset attrs

jq -cn \
    --arg method post --arg url "$url" \
    --arg header "name=Content-Type,value=$(b64 application/json)" \
    --arg body "$(b64 "$body")" \
    --arg s1 "name=token,value=$(b64 "$bot_token")" \
    --arg s2 "name=chat_id,value=$(b64 "$chat_id")" \
    --arg comment "Managed by proxmox/scripts/notifications.sh" \
    '{method: $method, url: $url, header: [$header], body: $body,
      secret: [$s1, $s2], comment: $comment}' >"$tmp/target.json"
unset bot_token chat_id

if [[ $live_target == null ]]; then
    jq -c --arg n "$target" '. + {name: $n}' "$tmp/target.json" |
        call POST /cluster/notifications/endpoints/webhook \
            --header 'Content-Type: application/json' --data @- >/dev/null
    echo "Created webhook target '$target'."
else
    call PUT "/cluster/notifications/endpoints/webhook/$target" \
        --header 'Content-Type: application/json' --data @"$tmp/target.json" >/dev/null
    echo "Updated webhook target '$target'."
fi

if [[ $live_matcher == null ]]; then
    jq -c --arg n "$matcher" '. + {name: $n}' <<<"$desired_matcher" |
        call POST /cluster/notifications/matchers \
            --header 'Content-Type: application/json' --data @- >/dev/null
    echo "Created matcher '$matcher'."
else
    call PUT "/cluster/notifications/matchers/$matcher" \
        --header 'Content-Type: application/json' --data "$desired_matcher" >/dev/null
    echo "Updated matcher '$matcher'."
fi
