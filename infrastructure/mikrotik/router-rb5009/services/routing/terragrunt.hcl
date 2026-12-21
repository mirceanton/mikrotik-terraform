include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/routing?ref=v0.4.0"
}

inputs = {
  # Every LAN behind a WireGuard peer (its `routes` in network.hcl) is routed over the tunnel.
  # One route per peer: a second one would collide on the key and fail loudly.
  static_routes = merge([
    for name, p in local.net.hosts[local.net.wireguard.interface] : {
      for r in try(p.routes, []) : "${name}-via-vpn" => {
        dst_address = r
        gateway     = local.net.wireguard.interface
        comment     = "${p.comment} over WireGuard"
      }
    }
  ]...)
}
