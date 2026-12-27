# =================================================================================================
# WireGuard VPN server, its peers, and the routes to the networks behind them
# =================================================================================================
locals {
  net   = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  peers = local.net.hosts[local.net.wireguard.interface]
}

inputs = {
  wireguard_server = {
    name        = local.net.wireguard.interface
    comment     = "WireGuard VPN server"
    address     = "${cidrhost(local.net.wireguard.cidr, 1)}/${split("/", local.net.wireguard.cidr)[1]}"
    listen_port = 13231
  }

  # One peer per host on the WireGuard interface in network.hcl; `routes` are the LANs behind it
  wireguard_peers = {
    for name, peer in local.peers :
    name => { allowed_address = concat(["${peer.ip}/32"], try(peer.routes, [])), comment = peer.comment }
  }

  # One route per peer: a second one would collide on the key and fail loudly
  static_routes = merge([
    for name, peer in local.peers : {
      for route in try(peer.routes, []) : "${name}-via-vpn" => {
        dst_address = route
        gateway     = local.net.wireguard.interface
        comment     = "${peer.comment} over WireGuard"
      }
    }
  ]...)
}
