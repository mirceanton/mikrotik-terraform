# --- Filter Rules --------------------------------------------------------------
# Manages RouterOS IP firewall filter rules with deterministic ordering: the handwritten ones from
# `firewall.filter_rules`, and the ones generated from `flows` (see firewall_flows.tf).
#
# Rules are identified by their map key. Their position comes from the numeric `order` field (lower =
# evaluated first, ties broken by name): after all rules exist, a `routeros_move_items` resource
# reorders them on the router. Changing a rule's `order` therefore moves it instead of recreating it.

locals {
  filter_rules = merge(var.firewall.filter_rules, local.flow_rules)

  # Zero-padded, so that sorting the keys as strings gives the evaluation order
  filter_rules_by_order = {
    for name, rule in local.filter_rules : format("%04d-%s", rule.order, name) => name
  }
}

resource "routeros_ip_firewall_filter" "this" {
  for_each = local.filter_rules

  comment = coalesce(each.value.comment, "Managed by Terraform - ${each.key}")
  chain   = each.value.chain
  action  = each.value.action

  connection_state   = each.value.connection_state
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
  jump_target        = each.value.jump_target
  hw_offload         = each.value.hw_offload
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

# Reorder filter rules on the router to match the sorted sequence.
resource "routeros_move_items" "filter_rules" {
  count = length(local.filter_rules) > 0 ? 1 : 0

  resource_path = "/ip/firewall/filter"
  sequence      = [for k in sort(keys(local.filter_rules_by_order)) : routeros_ip_firewall_filter.this[local.filter_rules_by_order[k]].id]

  depends_on = [routeros_ip_firewall_filter.this]

  lifecycle {
    precondition {
      condition     = length(setintersection(keys(var.firewall.filter_rules), keys(local.flow_rules))) == 0
      error_message = "These filter rules have the same name as a flow's rule: ${join(", ", setintersection(keys(var.firewall.filter_rules), keys(local.flow_rules)))}."
    }
  }
}
