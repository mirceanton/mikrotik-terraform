# Runs offline: the providers are mocked, so no device or secret is needed.
mock_provider "routeros" {}
mock_provider "random" {}

variables {
  base = {
    hostname              = "ROUTER"
    timezone              = "UTC"
    ntp_servers           = ["time.example.com"]
    disable_ipv6          = true
    ip_services           = {}
    mac_server_interfaces = "none"
    users                 = {}
    groups                = {}
    ethernet_interfaces   = {}
    vlans = {
      Servers = { name = "Servers", vlan_id = 10 }
      Storage = { name = "Storage", vlan_id = 20 }
      Guest   = { name = "Guest", vlan_id = 30 }
    }
    certificate_common_name  = "10.0.10.1"
    certificate_country      = "RO"
    certificate_locality     = "City"
    certificate_organization = "Org"
    certificate_unit         = "Unit"
  }
  wan              = { name = "wan", interface = "ether1" }
  pppoe_username   = "user"
  pppoe_password   = "password"
  dhcp_servers     = {}
  dns              = { upstream_servers = ["192.0.2.53"] }
  wifi             = { country = "Romania", networks = {} }
  wifi_passphrases = {}
  wireguard_server = { name = "wg1", address = "10.0.99.1/24" }

  inventory = {
    hosts = {
      Servers = {
        node1 = { ip = "10.0.10.11", tags = ["cluster"] }
        node2 = { ip = "10.0.10.12", tags = ["cluster", "monitored"] }
      }
      Storage = { nas = { ip = "10.0.20.5", tags = ["exporters"] } }
      Guest   = { probe = { ip = "10.0.30.5", tags = ["exporters"] } }
    }
    tags = { cluster = "Cluster nodes", monitored = "Scraped hosts", exporters = "On two networks", unused = "On no host" }
  }

  firewall = {
    address_lists   = { cdn = { addresses = ["192.0.2.0/24"] } }
    interface_lists = { WAN = { interfaces = ["wan"] } }
    filter_rules = {
      guard        = { chain = "forward", action = "drop", in_interface = "Guest", out_interface_list = "!WAN", order = 1000 }
      drop-forward = { chain = "forward", action = "drop", order = 9000 }
      drop-input   = { chain = "input", action = "drop", order = 9010 }
    }
  }

  flows = {
    Storage = {
      inbound = {
        nfs = { from = ["cluster", "Guest"], to = "nas", allow = { tcp = ["2049"] }, why = "Volumes" }
      }
      outbound = {
        mail = { from = "nas", to = "internet", allow = { tcp = ["465"] }, why = "Alerts" }
      }
    }
    Servers = {
      inbound = {
        web      = { from = ["cdn"], to = "node1", allow = { tcp = ["443"] }, why = "Published site" }
        backup   = { from = ["Storage/nas"], to = "cluster", allow = { any = true }, why = "Backups" }
        from-tag = { from = ["exporters"], to = "monitored", allow = { icmp = true }, why = "Tag on two VLANs" }
      }
      outbound = {
        router-api = { from = "cluster", to = "router", allow = { tcp = ["443"] }, why = "external-dns" }
        cdn        = { to = "cdn", allow = { any = true }, why = "Address list" }
      }
    }
    Guest = {
      outbound = {
        internet = { to = "internet", allow = { tcp = ["80", "443"], udp = ["any"], icmp = true }, why = "Guests" }
      }
    }
  }
}

# --- What a flow becomes -------------------------------------------------------
run "inbound_flow" {
  command = plan

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].chain == "forward" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].action == "accept" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].in_interface == "Servers" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].src_address_list == "cluster" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].out_interface == "Storage" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].dst_address == "10.0.20.5" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].protocol == "tcp" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].dst_port == "2049" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-cluster-tcp"].comment == "Storage in: Volumes"
    )
    error_message = "An inbound flow has to match on the interface and address of both ends."
  }

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-Guest-tcp"].in_interface == "Guest" &&
      routeros_ip_firewall_filter.this["Storage-in-nfs-from-Guest-tcp"].src_address_list == null
    )
    error_message = "Each source of a flow has to be its own rule."
  }

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Servers-in-backup-from-Storage-nas-any"].src_address == "10.0.20.5" &&
      routeros_ip_firewall_filter.this["Servers-in-backup-from-Storage-nas-any"].dst_address_list == "cluster" &&
      routeros_ip_firewall_filter.this["Servers-in-backup-from-Storage-nas-any"].protocol == null
    )
    error_message = "A host has to match by address and a tag by address list."
  }
}

run "inbound_flow_from_the_internet" {
  command = plan

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Servers-in-web-from-cdn-tcp"].in_interface == "wan" &&
      routeros_ip_firewall_filter.this["Servers-in-web-from-cdn-tcp"].src_address_list == "cdn"
    )
    error_message = "A handwritten address list is on the internet, so it has to come in through the WAN."
  }
}

run "outbound_flow" {
  command = plan

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Storage-out-mail-tcp"].in_interface == "Storage" &&
      routeros_ip_firewall_filter.this["Storage-out-mail-tcp"].src_address == "10.0.20.5" &&
      routeros_ip_firewall_filter.this["Storage-out-mail-tcp"].out_interface == "wan" &&
      routeros_ip_firewall_filter.this["Servers-out-cdn-any"].out_interface == "wan" &&
      routeros_ip_firewall_filter.this["Servers-out-cdn-any"].dst_address_list == "cdn"
    )
    error_message = "An outbound flow has to leave through the WAN, and only from its source."
  }

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Servers-out-router-api-tcp"].chain == "input" &&
      routeros_ip_firewall_filter.this["Servers-out-router-api-tcp"].in_interface == "Servers" &&
      routeros_ip_firewall_filter.this["Servers-out-router-api-tcp"].src_address_list == "cluster" &&
      routeros_ip_firewall_filter.this["Servers-out-router-api-tcp"].out_interface == null
    )
    error_message = "A flow to the router has to be an input rule."
  }
}

run "one_rule_per_protocol" {
  command = plan

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Guest-out-internet-tcp"].dst_port == "80,443" &&
      routeros_ip_firewall_filter.this["Guest-out-internet-udp"].dst_port == null &&
      routeros_ip_firewall_filter.this["Guest-out-internet-icmp"].protocol == "icmp" &&
      routeros_ip_firewall_filter.this["Guest-out-internet-tcp"].src_address == null
    )
    error_message = "Each protocol has to be its own rule, with only its own ports."
  }
}

run "tag_is_followed_to_every_network" {
  command = plan

  assert {
    condition = (
      routeros_ip_firewall_filter.this["Servers-in-from-tag-from-exporters-on-Storage-icmp"].in_interface == "Storage" &&
      routeros_ip_firewall_filter.this["Servers-in-from-tag-from-exporters-on-Guest-icmp"].in_interface == "Guest"
    )
    error_message = "A tag on two networks needs a rule for each."
  }

  assert {
    condition     = toset([for entry in routeros_ip_firewall_addr_list.this : entry.address if entry.list == "cluster"]) == toset(["10.0.10.11", "10.0.10.12"])
    error_message = "A tag has to become an address list holding every host that carries it."
  }
}

run "flows_sit_between_the_guards_and_the_final_drop" {
  command = plan

  assert {
    condition = (
      [for key in sort(keys(local.filter_rules_by_order)) : local.filter_rules_by_order[key]][0] == "guard" &&
      reverse([for key in sort(keys(local.filter_rules_by_order)) : local.filter_rules_by_order[key]])[1] == "drop-forward" &&
      reverse([for key in sort(keys(local.filter_rules_by_order)) : local.filter_rules_by_order[key]])[0] == "drop-input"
    )
    error_message = "Flows have to come after every guard and before the final drops."
  }
}

# --- Mistakes in a flow --------------------------------------------------------
run "unknown_network" {
  command = plan
  variables { flows = { Storrage = { outbound = { x = { to = "internet", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_an_unknown_source" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["clutser"], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_one_unknown_source_of_two" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["cluster", "clutser"], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_nothing" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = [], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_the_router" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["router"], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_the_same_network" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Storage/nas"], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_from_an_unused_tag" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["unused"], to = "nas", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_to_a_host_on_another_network" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "node1", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_to_a_tag_on_another_network" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "cluster", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "inbound_to_nothing" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "outbound_to_another_network" {
  command = plan
  variables { flows = { Storage = { outbound = { x = { to = "Servers", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "outbound_to_a_host" {
  command = plan
  variables { flows = { Storage = { outbound = { x = { to = "Servers/node1", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "outbound_from_a_host_on_another_network" {
  command = plan
  variables { flows = { Storage = { outbound = { x = { from = "node1", to = "internet", allow = { any = true }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "nothing_allowed" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "nas", allow = {}, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "any_together_with_ports" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "nas", allow = { any = true, tcp = ["443"] }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "bad_port" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "nas", allow = { tcp = ["https"] }, why = "x" } } } } }
  expect_failures = [var.flows]
}

run "no_reason" {
  command = plan
  variables { flows = { Storage = { inbound = { x = { from = ["Guest"], to = "nas", allow = { any = true }, why = " " } } } } }
  expect_failures = [var.flows]
}

run "name_used_twice" {
  command = plan
  variables {
    inventory = { hosts = { Guest = {}, cluster = {} }, tags = { cluster = "Same name as a network" } }
    flows     = { Guest = { outbound = { x = { to = "internet", allow = { any = true }, why = "x" } } } }
  }
  expect_failures = [var.flows]
}

run "undescribed_tag" {
  command = plan
  variables {
    inventory = { hosts = { Servers = { node1 = { ip = "10.0.10.11", tags = ["clutser"] } } }, tags = { cluster = "Cluster nodes" } }
    flows     = {}
  }
  expect_failures = [var.inventory]
}

# --- Mistakes in a handwritten rule --------------------------------------------
run "unknown_address_list" {
  command = plan
  variables { firewall = { filter_rules = { x = { chain = "forward", action = "drop", src_address_list = "clutser", order = 1 } } } }
  expect_failures = [var.firewall]
}

run "unknown_interface_list" {
  command = plan
  variables { firewall = { filter_rules = { x = { chain = "forward", action = "drop", out_interface_list = "!WAM", order = 1 } } } }
  expect_failures = [var.firewall]
}

run "accept_after_the_flows" {
  command = plan
  variables { firewall = { filter_rules = { x = { chain = "forward", action = "accept", order = 9500 } } } }
  expect_failures = [var.firewall]
}

run "guard_after_the_flows" {
  command = plan
  variables {
    firewall = { filter_rules = {
      guard = { chain = "forward", action = "drop", in_interface = "Guest", order = 6000 }
      final = { chain = "forward", action = "drop", order = 9000 }
    } }
  }
  expect_failures = [var.firewall]
}

run "same_order_twice" {
  command = plan
  variables {
    firewall = { filter_rules = {
      a = { chain = "forward", action = "accept", order = 10 }
      b = { chain = "forward", action = "drop", order = 10 }
    } }
  }
  expect_failures = [var.firewall]
}

run "order_with_five_digits" {
  command = plan
  variables { firewall = { filter_rules = { x = { chain = "forward", action = "drop", order = 10000 } } } }
  expect_failures = [var.firewall]
}

run "rule_named_like_a_flow" {
  command = plan
  variables {
    firewall = {
      address_lists = { cdn = { addresses = ["192.0.2.0/24"] } }
      filter_rules  = { Storage-in-nfs-from-cluster-tcp = { chain = "forward", action = "drop", order = 1 } }
    }
  }
  expect_failures = [routeros_move_items.filter_rules]
}
