# --- Address Lists -------------------------------------------------------------
# Manages RouterOS IP firewall address lists and their entries. Address lists
# group IP addresses or subnets so they can be referenced collectively in
# firewall rules. There is one per inventory tag, plus the ones in `firewall.address_lists`.

resource "routeros_ip_firewall_addr_list" "this" {
  for_each = local.address_list_entries

  list    = each.value.list
  address = each.value.address
  comment = coalesce(each.value.comment, "Managed by Terraform - ${each.value.list}")
}

# --- Address List Entries ------------------------------------------------------
# Flattens the nested address lists into a map keyed by
# "list_name/address" so that each entry can be managed independently
# via for_each.

locals {
  address_lists = merge(var.firewall.address_lists, {
    for tag, description in var.inventory.tags : tag => {
      comment   = description
      addresses = [for host in local.inventory_hosts : host.ip if contains(host.tags, tag)]
    }
  })

  address_list_entries = merge([
    for list_name, list_config in local.address_lists : {
      for address in list_config.addresses :
      "${list_name}/${address}" => {
        list    = list_name
        address = address
        comment = list_config.comment
      }
    }
  ]...)
}

# --- Interface Lists -----------------------------------------------------------
# Manages RouterOS interface lists and their members. Interface lists group
# physical or virtual interfaces so they can be referenced collectively in
# firewall rules (e.g., "WAN", "LAN").

resource "routeros_interface_list" "this" {
  for_each = var.firewall.interface_lists

  name    = each.key
  comment = each.value.comment
}

# --- Interface List Members ---------------------------------------------------
# Flattens the nested interface lists into a map keyed by
# "list_name/interface_name" so that each membership can be managed
# independently via for_each.

locals {
  interface_list_members = merge([
    for list_name, list_config in var.firewall.interface_lists : {
      for interface in list_config.interfaces :
      "${list_name}/${interface}" => {
        list      = list_name
        interface = interface
      }
    }
  ]...)
}

resource "routeros_interface_list_member" "this" {
  for_each = local.interface_list_members

  list      = routeros_interface_list.this[each.value.list].name
  interface = each.value.interface

  # Members are given by name, so these have to exist first
  depends_on = [
    module.base,
    routeros_interface_pppoe_client.wan,
    routeros_interface_wireguard.server,
  ]
}
