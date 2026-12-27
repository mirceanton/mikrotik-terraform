# =================================================================================================
# Hardening. RoMON is disabled by hand (`/tool romon set enabled=no`), as the provider has no
# resource for it.
# =================================================================================================

# RouterOS always creates this account, with this ID. It is imported and disabled, not removed.
import {
  to = routeros_system_user.factory_admin
  id = "*1"
}

resource "routeros_system_user" "factory_admin" {
  name     = "admin"
  group    = "full"
  disabled = true
  comment  = "Factory admin account, disabled"
}

# --- Neighbor Discovery --------------------------------------------------------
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
