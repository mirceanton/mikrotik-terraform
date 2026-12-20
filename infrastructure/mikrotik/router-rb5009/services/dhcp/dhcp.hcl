# Shared DHCP server config. Each unit's directory name picks its VLAN from network.hcl
# (dhcp/utils -> Utils), so a unit is nothing but includes.
dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

locals {
  net    = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  vlan   = { for k, v in local.net.vlans : lower(k) => v }[basename(get_terragrunt_dir())]
  router = local.net.router[local.vlan.name]
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/dhcp-server?ref=v0.4.0"
}

inputs = {
  interface = local.vlan.name
  address   = local.router.address
  network   = local.vlan.cidr
  gateway   = try(local.vlan.routed, true) ? local.router.ip : null
  dhcp_pool = ["${cidrhost(local.vlan.cidr, local.vlan.dhcp_pool[0])}-${cidrhost(local.vlan.cidr, local.vlan.dhcp_pool[1])}"]
  dns_servers = (
    try(local.vlan.dns, "router") == "public"
    ? concat(local.net.external.dns_resolvers.cloudflare, local.net.external.dns_resolvers.google)
    : [local.router.ip]
  )
  domain = local.vlan.domain

  # Every host on this VLAN with a MAC gets a static lease named after it.
  static_leases = {
    for name, h in local.net.hosts[local.vlan.name] :
    h.ip => { name = name, mac = h.mac } if try(h.mac, null) != null
  }
}
