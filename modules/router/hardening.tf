# =================================================================================================
# Hardening. RoMON is disabled by hand (`/tool romon set enabled=no`), as the provider has no
# resource for it.
# =================================================================================================

# RouterOS always creates this account, so it is disabled instead of removed. It has to be imported
# before the first apply, which the unit does: an `import` block in a module breaks `tofu test`.
resource "routeros_system_user" "factory_admin" {
  name     = "admin"
  group    = "full"
  disabled = true
  comment  = "Factory admin account, disabled"
}

# --- Neighbor Discovery --------------------------------------------------------
# MNDP/CDP/LLDP announce the router's model, version and addresses to everyone on a VLAN, so they
# only run where that is wanted.

resource "routeros_interface_list" "neighbor_discovery" {
  name    = "NEIGHBOR_DISCOVERY"
  comment = "Interfaces neighbor discovery runs on"
}

resource "routeros_interface_list_member" "neighbor_discovery" {
  for_each = toset(var.neighbor_discovery_vlans)

  list      = routeros_interface_list.neighbor_discovery.name
  interface = module.base.vlan_interfaces[each.key].name
}

resource "routeros_ip_neighbor_discovery_settings" "this" {
  discover_interface_list = routeros_interface_list.neighbor_discovery.name

  depends_on = [routeros_interface_list_member.neighbor_discovery]
}
