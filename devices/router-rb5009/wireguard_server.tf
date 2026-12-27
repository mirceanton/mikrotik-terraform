# =================================================================================================
# WireGuard VPN server
# =================================================================================================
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
