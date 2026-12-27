#!/usr/bin/env bash
# One-off: moves every device's base config into `module.base`, and merges the old per-service router
# states into the single router-rb5009 state. Never contacts the devices. Delete this once used.
#
#   scripts/migrate-states.sh <workdir>          download the states and convert them locally
#   scripts/migrate-states.sh <workdir> --push   ...then upload the converted states
#
# Needs the B2 credentials (AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY), and MIKROTIK_* / PPPOE_* for
# --push. <workdir> must be outside the repo: it holds the original states, in plain text, as the
# backup. States already in it are reused instead of downloaded. The old service states are left in
# the bucket. CD must stay paused from before this runs until the refactor is merged.
set -euo pipefail

BUCKET="tfstate-mikrotik-terraform"
ENDPOINT="https://s3.eu-central-003.backblazeb2.com"
ROUTER="router-rb5009"
REPO="$(cd "$(dirname "$0")/.." && pwd)"

DEVICES=("$ROUTER" switch-crs310 switch-hex ap-capxl)
SERVICES=(
  capsman cloud dns-server firewall pppoe-client routing wireguard/server wireguard/peers
  dhcp/dmz dhcp/guest dhcp/management dhcp/services dhcp/storage dhcp/trusted dhcp/untrusted dhcp/utils
)

WORK="${1:?usage: $0 <workdir> [--push]}"
MODE="${2:-}"
[[ -z "$MODE" || "$MODE" == "--push" ]] || { echo "Unknown option: $MODE" >&2; exit 1; }
umask 077
mkdir -p "$WORK/original" "$WORK/remaining" "$WORK/merged"
WORK="$(cd "$WORK" && pwd)"
case "$WORK/" in "$REPO"/*) echo "The workdir must be outside the repo" >&2; exit 1 ;; esac
OUT="$WORK/merged/$ROUTER.tfstate" # where move() puts things

local_name() { echo "${1//\//_}.tfstate"; }

fetch() { # <state key> <file>
  [[ -s "$2" ]] && return
  aws s3 cp --only-show-errors --endpoint-url "$ENDPOINT" "s3://$BUCKET/$1/tfstate.json" "$2.part"
  mv "$2.part" "$2"
}

addresses() { (cd "$WORK" && tofu state list -state="$1"); }
# Without the index: moving a whole resource moves all of its instances
resources() { addresses "$1" | sed -E 's/\[.*$//' | sort -u; }

move() { # <source state> <old address> <new address>
  # Passing the same file as both -state and -state-out loses the moved resources
  local args=(-backup=/dev/null -state="$1")
  [[ "$1" == "$OUT" ]] || args+=(-backup-out=/dev/null -state-out="$OUT")
  (cd "$WORK" && tofu state mv "${args[@]}" "$2" "$3" >/dev/null)
}

move_into() { # <source state> <module address>
  local r
  for r in $(resources "$1"); do move "$1" "$r" "$2.$r"; done
}

# --- Download --------------------------------------------------------------------------------------
for d in "${DEVICES[@]}"; do fetch "mikrotik/$d" "$WORK/original/$d.tfstate"; done
for s in "${SERVICES[@]}"; do fetch "mikrotik/$ROUTER/services/$s" "$WORK/original/$(local_name "$s")"; done

rm -f "$WORK"/remaining/*.tfstate "$WORK"/merged/*.tfstate
cp "$WORK"/original/*.tfstate "$WORK/remaining/"
for d in "${DEVICES[@]}"; do
  mv "$WORK/remaining/$d.tfstate" "$WORK/merged/$d.tfstate"
  if [[ "$(addresses "$WORK/merged/$d.tfstate")" == *module.* ]]; then
    echo "The $d state already contains modules, so it was migrated before. Stopping." >&2
    exit 1
  fi
done

total() { for f in "$@"; do addresses "$f"; done | wc -l | tr -d ' '; }
before="$(total "$WORK"/original/*.tfstate)"

# --- Convert ---------------------------------------------------------------------------------------
for d in "${DEVICES[@]}"; do
  echo "Moving the base config of $d into module.base"
  OUT="$WORK/merged/$d.tfstate"
  move_into "$OUT" module.base
done
OUT="$WORK/merged/$ROUTER.tfstate"

for s in "${SERVICES[@]}"; do
  echo "Merging $s"
  src="$WORK/remaining/$(local_name "$s")"
  case "$s" in
    capsman) move_into "$src" module.capsman ;;
    dns-server) move_into "$src" module.dns ;;
    dhcp/dmz) move_into "$src" 'module.dhcp["DMZ"]' ;;
    dhcp/*)
      vlan="${s#dhcp/}"
      vlan="$(printf '%s' "${vlan:0:1}" | tr '[:lower:]' '[:upper:]')${vlan:1}"
      move_into "$src" "module.dhcp[\"$vlan\"]"
      ;;
    firewall)
      # Rules used to be keyed "<order>-<name>", now just "<name>"
      addresses "$src" | grep -E '^routeros_ip_firewall_(filter|nat)\.' | while IFS= read -r old; do
        move "$src" "$old" "module.firewall.$(sed -E 's/\["[0-9]+-/["/' <<<"$old")" </dev/null
      done
      move_into "$src" module.firewall
      ;;
    pppoe-client)
      move "$src" routeros_interface_pppoe_client.this routeros_interface_pppoe_client.wan
      ;;
    cloud)
      move "$src" routeros_ip_cloud.this routeros_ip_cloud.ddns
      move "$src" routeros_ip_cloud_advanced.this routeros_ip_cloud_advanced.ddns
      ;;
    routing)
      move "$src" 'routeros_ip_route.this["ashome-via-vpn"]' routeros_ip_route.ashome
      ;;
    wireguard/server)
      move "$src" routeros_interface_wireguard.this routeros_interface_wireguard.server
      move "$src" routeros_ip_address.this routeros_ip_address.wireguard
      ;;
    wireguard/peers)
      move "$src" routeros_wireguard_keys.peers routeros_wireguard_keys.peers
      move "$src" routeros_interface_wireguard_peer.this routeros_interface_wireguard_peer.peers
      ;;
  esac

  if [[ -n "$(addresses "$src")" ]]; then
    echo "Resources left behind in $s:" >&2
    addresses "$src" >&2
    exit 1
  fi
done

after="$(total "$WORK"/merged/*.tfstate)"
if ((before != after)); then
  echo "Had $before resources before but $after after. Stopping." >&2
  exit 1
fi
echo "Converted $after resources into $WORK/merged"

# --- Upload ----------------------------------------------------------------------------------------
if [[ "$MODE" == "--push" ]]; then
  for d in "${DEVICES[@]}"; do
    echo "Pushing $d"
    (cd "$REPO/infrastructure/mikrotik/$d" && terragrunt run -- state push "$WORK/merged/$d.tfstate")
  done
  echo "Pushed. Now run 'terragrunt run --all -- plan' in infrastructure/mikrotik: it should show no changes."
  echo "To undo: raise 'serial' in the files in $WORK/original above the pushed ones, and push those."
else
  echo "Nothing was uploaded. Run again with --push to do that."
fi
