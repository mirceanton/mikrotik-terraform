include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/wireguard-server?ref=v0.4.0"
}

inputs = {
  name        = local.net.wireguard.interface
  address     = local.net.wireguard_router_address
  listen_port = 13231
  comment     = "WireGuard VPN server"
}
