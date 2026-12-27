# =================================================================================================
# WireGuard VPN server
# =================================================================================================
resource "routeros_interface_wireguard" "server" {
  name        = var.wireguard_server.name
  comment     = var.wireguard_server.comment
  listen_port = var.wireguard_server.listen_port
  mtu         = 1420
  disabled    = false

  depends_on = [module.base]
}

resource "routeros_ip_address" "wireguard" {
  address   = var.wireguard_server.address
  interface = routeros_interface_wireguard.server.name
  comment   = var.wireguard_server.comment
  disabled  = false
}
