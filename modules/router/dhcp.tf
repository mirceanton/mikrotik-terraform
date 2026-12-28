# =================================================================================================
# One DHCP server per VLAN, including the router's own address on it
# =================================================================================================
module "dhcp" {
  source   = "./modules/dhcp-server"
  for_each = var.dhcp_servers

  # Read from the base module, so that a VLAN is created before its DHCP server and destroyed after it
  interface     = module.base.vlan_interfaces[each.key].name
  network       = each.value.network
  address       = "${cidrhost(each.value.network, 1)}/${split("/", each.value.network)[1]}"
  gateway       = each.value.gateway ? cidrhost(each.value.network, 1) : null
  dhcp_pool     = [each.value.dhcp_pool]
  dns_servers   = coalesce(each.value.dns_servers, [cidrhost(each.value.network, 1)])
  domain        = each.value.domain
  static_leases = each.value.static_leases
}
