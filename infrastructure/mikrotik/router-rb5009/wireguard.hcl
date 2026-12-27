# =================================================================================================
# WireGuard VPN server, its peers, and the routes to the networks behind them
# =================================================================================================
inputs = {
  wireguard_server = {
    name        = "wg1"
    comment     = "WireGuard VPN server"
    address     = "172.16.69.1/24"
    listen_port = 13231
  }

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

  static_routes = {
    "ashome-via-vpn" = {
      dst_address = "192.168.10.0/24"
      gateway     = "wg1"
      comment     = "AS Home over WireGuard"
    }
  }
}
