# =================================================================================================
# WireGuard peers. Their keys are generated here and only exist in the state; read them from the
# `wireguard_peers` output.
# =================================================================================================
resource "routeros_wireguard_keys" "peers" {
  for_each = var.wireguard_peers
  number   = 1
}

resource "routeros_interface_wireguard_peer" "peers" {
  for_each = var.wireguard_peers

  interface       = routeros_interface_wireguard.server.name
  public_key      = routeros_wireguard_keys.peers[each.key].keys[0].public
  allowed_address = each.value.allowed_address
  comment         = each.value.comment
}
