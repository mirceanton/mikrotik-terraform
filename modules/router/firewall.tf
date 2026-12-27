# =================================================================================================
# Firewall
# =================================================================================================
module "firewall" {
  source = "../firewall"

  address_lists   = var.firewall.address_lists
  interface_lists = var.firewall.interface_lists
  nat_rules       = var.firewall.nat_rules
  filter_rules    = var.firewall.filter_rules

  # The rules refer to these interfaces by name, so they have to exist first
  depends_on = [
    module.base,
    routeros_interface_pppoe_client.wan,
    routeros_interface_wireguard.server,
  ]
}
