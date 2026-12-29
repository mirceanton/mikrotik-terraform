# =================================================================================================
# One DHCP server per VLAN in network.hcl. Each also creates the router's own address on that VLAN
# (.1), and a DNS record for every static lease. Deleting a VLAN there destroys all of it.
#
# Careful with Management: its .1 is the address OpenTofu reaches the router on.
# =================================================================================================
locals {
  net        = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  public_dns = concat(local.net.external.dns_resolvers.cloudflare, local.net.external.dns_resolvers.google)
}

inputs = {
  dhcp_servers = {
    for name, vlan in local.net.vlans : name => {
      gateway     = try(vlan.gateway, true)
      network     = vlan.cidr
      dhcp_pool   = join("-", [for host in vlan.dhcp_pool : cidrhost(vlan.cidr, host)])
      domain      = vlan.domain
      dns_servers = try(vlan.dns, "router") == "public" ? local.public_dns : null # null: the router

      # Every host on this VLAN with a MAC gets a static lease named after it
      static_leases = {
        for host_name, host in local.net.hosts[name] :
        host.ip => { name = host_name, mac = host.mac } if can(host.mac)
      }
    }
  }
}
