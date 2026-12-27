# =================================================================================================
# WireGuard VPN server, its peers, and the routes that go through it.
# Peer keys are generated here and only exist in the state; the 1password unit copies them out.
# =================================================================================================
locals {
  wireguard_peers = {
    "ashome"          = { allowed_address = ["172.16.69.10/32", "192.168.10.0/24"], comment = "AS Home" }
    "mirkphone"       = { allowed_address = ["172.16.69.11/32"], comment = "Mirkphone" }
    "soarephone"      = { allowed_address = ["172.16.69.12/32"], comment = "Cristi Soare Mobil" }
    "vladputer"       = { allowed_address = ["172.16.69.13/32"], comment = "Vlad Computer" }
    "mirkbook"        = { allowed_address = ["172.16.69.14/32"], comment = "Mirk MacBook" }
    "bomkphone"       = { allowed_address = ["172.16.69.15/32"], comment = "BomkiPhone" }
    "mogavision"      = { allowed_address = ["172.16.69.16/32"], comment = "Televizor Moga" }
    "anabook"         = { allowed_address = ["172.16.69.17/32"], comment = "Ana Book" }
    "gradphone"       = { allowed_address = ["172.16.69.18/32"], comment = "Cristi Gradi Phone" }
    "anaphone"        = { allowed_address = ["172.16.69.19/32"], comment = "Ana Phone" }
    "sorinvienatv"    = { allowed_address = ["172.16.69.20/32"], comment = "Sorin TV Viena" }
    "sorinvienamobil" = { allowed_address = ["172.16.69.21/32"], comment = "Sorin Mobil Viena" }
    "soarebook"       = { allowed_address = ["172.16.69.22/32"], comment = "Cristi Soare MacBook" }
    "soarepad"        = { allowed_address = ["172.16.69.23/32"], comment = "Cristi Soare iPad" }
  }
}

resource "routeros_interface_wireguard" "server" {
  name        = "wg1"
  comment     = "WireGuard VPN server"
  listen_port = 13231
  mtu         = 1420
  disabled    = false

  depends_on = [module.base]
}

resource "routeros_ip_address" "wireguard" {
  address   = "172.16.69.1/24"
  interface = routeros_interface_wireguard.server.name
  comment   = "WireGuard VPN server"
  disabled  = false
}

resource "routeros_wireguard_keys" "peers" {
  for_each = local.wireguard_peers
  number   = 1
}

resource "routeros_interface_wireguard_peer" "peers" {
  for_each = local.wireguard_peers

  interface       = routeros_interface_wireguard.server.name
  public_key      = routeros_wireguard_keys.peers[each.key].keys[0].public
  allowed_address = each.value.allowed_address
  comment         = each.value.comment
}

resource "routeros_ip_route" "ashome" {
  dst_address = "192.168.10.0/24"
  gateway     = routeros_interface_wireguard.server.name
  comment     = "AS Home over WireGuard"
  disabled    = false
  blackhole   = false
}
