include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependency "wireguard_server" {
  config_path = find_in_parent_folders("wireguard/server")
}

locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/wireguard-peers?ref=v0.4.0"
}

inputs = {
  interface = dependency.wireguard_server.outputs.name

  # One peer per host on the WireGuard interface in network.hcl; `routes` are LANs behind it.
  peers = {
    for name, p in local.net.hosts[local.net.wireguard.interface] :
    name => { allowed_address = concat(["${p.ip}/32"], try(p.routes, [])), comment = p.comment }
  }
}
