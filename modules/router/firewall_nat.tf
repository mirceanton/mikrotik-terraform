# --- NAT Rules ----------------------------------------------------------------
# Manages RouterOS IP firewall NAT rules with deterministic ordering.
#
# Rules are identified by their map key. Their position comes from the numeric `order` field (lower =
# evaluated first, ties broken by name): after all rules exist, a `routeros_move_items` resource
# reorders them on the router. Changing a rule's `order` therefore moves it instead of recreating it.

locals {
  # Zero-padded, so that sorting the keys as strings gives the evaluation order
  nat_rules_by_order = {
    for name, rule in var.firewall.nat_rules : format("%04d-%s", rule.order, name) => name
  }
}

resource "routeros_ip_firewall_nat" "this" {
  for_each = var.firewall.nat_rules

  comment = coalesce(each.value.comment, "Managed by Terraform - ${each.key}")
  chain   = each.value.chain
  action  = each.value.action

  connection_rate    = each.value.connection_rate
  in_interface       = each.value.in_interface
  out_interface      = each.value.out_interface
  in_interface_list  = each.value.in_interface_list
  out_interface_list = each.value.out_interface_list
  protocol           = each.value.protocol
  dst_port           = each.value.dst_port
  src_port           = each.value.src_port
  src_address        = each.value.src_address
  dst_address        = each.value.dst_address
  src_address_list   = each.value.src_address_list
  dst_address_list   = each.value.dst_address_list
  to_addresses       = each.value.to_addresses
  to_ports           = each.value.to_ports
  log                = each.value.log
  log_prefix         = each.value.log_prefix

  # Rules refer to lists and interfaces by name, so those have to exist first
  depends_on = [
    module.base,
    routeros_interface_pppoe_client.wan,
    routeros_interface_wireguard.server,
    routeros_interface_list.this,
    routeros_ip_firewall_addr_list.this,
  ]

  lifecycle {
    create_before_destroy = true
  }
}

# Reorder NAT rules on the router to match the sorted sequence.
resource "routeros_move_items" "nat_rules" {
  count = length(var.firewall.nat_rules) > 0 ? 1 : 0

  resource_path = "/ip/firewall/nat"
  sequence      = [for k in sort(keys(local.nat_rules_by_order)) : routeros_ip_firewall_nat.this[local.nat_rules_by_order[k]].id]

  depends_on = [routeros_ip_firewall_nat.this]
}
