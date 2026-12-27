#!/usr/bin/env bash
# One-off: merges the old per-service router states into the single router-rb5009 state, and renames
# the resources to their new addresses. Never contacts the router. Delete this once it has been used.
#
#   scripts/migrate-router-state.sh <workdir>          download the states and merge them locally
#   scripts/migrate-router-state.sh <workdir> --push   ...then upload the merged state
#
# Needs the B2 credentials (AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY), and MIKROTIK_* / PPPOE_* for
# --push. <workdir> must be outside the repo: it holds the original states, in plain text, as the
# backup. States already in it are reused instead of downloaded. The old service states are left in
# the bucket. CD must stay paused from before this runs until the refactor is merged.
set -euo pipefail

BUCKET="tfstate-mikrotik-terraform"
ENDPOINT="https://s3.eu-central-003.backblazeb2.com"
ROUTER="mikrotik/router-rb5009"
REPO="$(cd "$(dirname "$0")/.." && pwd)"

SERVICES=(
  capsman cloud dns-server firewall pppoe-client routing wireguard/server wireguard/peers
  dhcp/dmz dhcp/guest dhcp/management dhcp/services dhcp/storage dhcp/trusted dhcp/untrusted dhcp/utils
)

WORK="${1:?usage: $0 <workdir> [--push]}"
MODE="${2:-}"
[[ -z "$MODE" || "$MODE" == "--push" ]] || { echo "Unknown option: $MODE" >&2; exit 1; }
umask 077
mkdir -p "$WORK/original" "$WORK/remaining"
WORK="$(cd "$WORK" && pwd)"
case "$WORK/" in "$REPO"/*) echo "The workdir must be outside the repo" >&2; exit 1 ;; esac
OUT="$WORK/merged.tfstate"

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

move_all() { # <source state> [module address, with a trailing dot]
  local r
  for r in $(resources "$1"); do move "$1" "$r" "${2:-}$r"; done
}

# --- Download --------------------------------------------------------------------------------------
fetch "$ROUTER" "$WORK/original/base.tfstate"
for s in "${SERVICES[@]}"; do fetch "$ROUTER/services/$s" "$WORK/original/$(local_name "$s")"; done

rm -f "$WORK"/remaining/*.tfstate
cp "$WORK"/original/*.tfstate "$WORK/remaining/"
mv "$WORK/remaining/base.tfstate" "$OUT"
if [[ "$(addresses "$OUT")" == *module.* ]]; then
  echo "The router state already contains modules, so it was migrated before. Stopping." >&2
  exit 1
fi

before="$(addresses "$OUT" | wc -l)"
for s in "${SERVICES[@]}"; do
  before=$((before + $(addresses "$WORK/remaining/$(local_name "$s")" | wc -l)))
done

# --- Merge -----------------------------------------------------------------------------------------
echo "Moving the base config into module.base"
move_all "$OUT" module.base.

# This user is renamed in the same change. Renaming it here too keeps its password.
for r in random_password.passwords routeros_system_user.users; do
  move "$OUT" "module.base.${r}[\"external-dns\"]" "module.base.${r}[\"external-dns-home\"]"
done

for s in "${SERVICES[@]}"; do
  echo "Merging $s"
  src="$WORK/remaining/$(local_name "$s")"
  case "$s" in
    capsman | dns-server) move_all "$src" ;;
    dhcp/dmz) move_all "$src" 'module.dhcp["DMZ"].' ;;
    dhcp/*)
      vlan="${s#dhcp/}"
      vlan="$(printf '%s' "${vlan:0:1}" | tr '[:lower:]' '[:upper:]')${vlan:1}"
      move_all "$src" "module.dhcp[\"$vlan\"]."
      ;;
    firewall)
      # Rules used to be keyed "<order>-<name>", now just "<name>"
      addresses "$src" | grep -E '^routeros_ip_firewall_(filter|nat)\.' | while IFS= read -r old; do
        move "$src" "$old" "$(sed -E 's/\["[0-9]+-/["/' <<<"$old")" </dev/null
      done
      move_all "$src"
      ;;
    pppoe-client)
      move "$src" routeros_interface_pppoe_client.this routeros_interface_pppoe_client.wan
      ;;
    cloud)
      move "$src" routeros_ip_cloud.this routeros_ip_cloud.ddns
      move "$src" routeros_ip_cloud_advanced.this routeros_ip_cloud_advanced.ddns
      ;;
    routing)
      move "$src" routeros_ip_route.this routeros_ip_route.static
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

after="$(addresses "$OUT" | wc -l)"
if ((before != after)); then
  echo "Had $((before)) resources before the merge but $((after)) after it. Stopping." >&2
  exit 1
fi
echo "Merged $((after)) resources into $OUT"

# --- Upload ----------------------------------------------------------------------------------------
if [[ "$MODE" == "--push" ]]; then
  (cd "$REPO/infrastructure/$ROUTER" && terragrunt run -- state push "$OUT")
  echo "Pushed. Now run 'terragrunt plan' in infrastructure/$ROUTER: only the syslog src_address, the name and comment of the external-dns-home user, and the removed nas.svc DNS record should change."
  echo "To undo: raise 'serial' in $WORK/original/base.tfstate above the pushed one, and push that."
else
  echo "Nothing was uploaded. Run again with --push to do that."
fi
