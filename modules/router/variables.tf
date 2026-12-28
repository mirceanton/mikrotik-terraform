variable "base" {
  type        = any
  description = "Inputs for the base module, as an object (see modules/base/variables.tf)."
}

variable "neighbor_discovery_vlans" {
  type        = list(string)
  default     = []
  description = "VLANs to run neighbor discovery (MNDP/CDP/LLDP) on. It is off everywhere else."
}

variable "wan" {
  type = object({
    name      = string
    comment   = optional(string, "")
    interface = string
  })
  description = "PPPoE uplink: the name of the client interface, and the ethernet port it runs on."
}

variable "pppoe_username" {
  type        = string
  sensitive   = true
  description = "PPPoE username from the ISP."
}

variable "pppoe_password" {
  type        = string
  sensitive   = true
  description = "PPPoE password from the ISP."
}

variable "dhcp_servers" {
  type = map(object({
    network     = string
    dhcp_pool   = string
    domain      = string
    gateway     = optional(bool, true)
    dns_servers = optional(list(string))
    static_leases = optional(map(object({
      name              = string
      mac               = string
      create_dns_record = optional(bool)
      match_subdomain   = optional(bool)
    })), {})
  }))
  default     = {}
  description = "Map of VLAN names to their DHCP server. The router takes the first address of `network` and is the gateway, unless `gateway` is false: then DHCP hands out no gateway. It is also the DNS server unless `dns_servers` is set."
}

variable "dns" {
  type = object({
    upstream_servers = list(string)
    adlist_url       = optional(string)
    static_records = optional(map(object({
      type            = string
      address         = optional(string)
      cname           = optional(string)
      mx_exchange     = optional(string)
      mx_preference   = optional(number)
      srv_port        = optional(number)
      srv_target      = optional(string)
      srv_priority    = optional(number)
      srv_weight      = optional(number)
      text            = optional(string)
      ttl             = optional(string)
      match_subdomain = optional(bool, false)
      disabled        = optional(bool, false)
      comment         = optional(string, "")
    })), {})
  })
  description = "DNS server settings. `static_records` maps a record's full name to its type and data; `adlist_url` is a block list, or null for none."

  validation {
    condition     = length(var.dns.upstream_servers) > 0
    error_message = "At least one upstream DNS server must be specified."
  }

  validation {
    condition = alltrue([
      for record in values(var.dns.static_records) :
      contains(["A", "AAAA", "CNAME", "FWD", "MX", "NS", "NXDOMAIN", "SRV", "TXT"], record.type)
    ])
    error_message = "Record type must be one of: A, AAAA, CNAME, FWD, MX, NS, NXDOMAIN, SRV, TXT."
  }
}

variable "wifi" {
  type = object({
    country        = string
    upgrade_policy = optional(string, "none")
    channel_settings = optional(map(object({
      frequency         = optional(list(string))
      skip_dfs_channels = optional(string)
      width             = optional(string)
      reselect_interval = optional(string)
      reselect_time     = optional(string)
    })), {})
    networks = map(object({
      ssid             = string
      band             = string
      vlan_id          = number
      client_isolation = optional(bool, false)
    }))
  })
  description = "WiFi settings. `channel_settings` is keyed by band. Of the networks on one band, the first by name is the main SSID."

  validation {
    condition     = contains(["none", "suggest-same-version", "require-same-version"], var.wifi.upgrade_policy)
    error_message = "upgrade_policy must be one of: none, suggest-same-version, require-same-version."
  }

  validation {
    condition = alltrue([
      for band in concat(keys(var.wifi.channel_settings), values(var.wifi.networks)[*].band) :
      contains(["2ghz-ax", "5ghz-ax", "2ghz-n", "5ghz-n", "5ghz-ac"], band)
    ])
    error_message = "Bands must be one of: 2ghz-ax, 5ghz-ax, 2ghz-n, 5ghz-n, 5ghz-ac."
  }

  validation {
    condition = alltrue([
      for v in values(var.wifi.channel_settings) :
      v.skip_dfs_channels == null || contains(["disabled", "10min-cac", "all"], coalesce(v.skip_dfs_channels, "all"))
    ])
    error_message = "skip_dfs_channels must be one of: disabled, 10min-cac, all."
  }

  validation {
    condition     = alltrue([for v in values(var.wifi.networks) : v.vlan_id >= 1 && v.vlan_id <= 4094])
    error_message = "vlan_id must be between 1 and 4094."
  }
}

variable "wifi_passphrases" {
  type        = map(string)
  sensitive   = true
  description = "Map of network keys from `wifi.networks` to their passphrases."

  validation {
    condition     = alltrue([for k in keys(var.wifi.networks) : try(length(var.wifi_passphrases[k]) >= 8 && length(var.wifi_passphrases[k]) <= 63, false)])
    error_message = "Every network needs a passphrase of 8 to 63 characters."
  }
}

variable "wireguard_server" {
  type = object({
    name        = string
    comment     = optional(string, "")
    address     = string
    listen_port = optional(number, 51820)
  })
  description = "WireGuard interface, with the router's own address on it in CIDR notation."
}

variable "wireguard_peers" {
  type = map(object({
    allowed_address = list(string)
    comment         = optional(string, "")
  }))
  default     = {}
  description = "Map of WireGuard peer names to their allowed addresses. Key pairs are generated."
}

variable "static_routes" {
  type = map(object({
    dst_address = string
    gateway     = string
    comment     = optional(string)
  }))
  default     = {}
  description = "Map of static routes. `gateway` is an IP address or an interface name."
}

variable "inventory" {
  type = object({
    hosts = map(map(object({
      ip   = string
      tags = optional(list(string), [])
    })))
    tags = optional(map(string), {})
  })
  default     = { hosts = {} }
  description = "The hosts on the network, keyed by the interface they sit behind (a VLAN, or the WireGuard interface) and then by name. `tags` describes every tag in use; each one becomes an address list."

  validation {
    condition     = length(setsubtract(flatten([for hosts in values(var.inventory.hosts) : values(hosts)[*].tags]), keys(var.inventory.tags))) == 0
    error_message = "These tags are used by a host but not described in `tags`: ${join(", ", setsubtract(flatten([for hosts in values(var.inventory.hosts) : values(hosts)[*].tags]), keys(var.inventory.tags)))}."
  }
}

variable "flows" {
  type = map(object({
    inbound = optional(map(object({
      from = list(string)
      to   = string
      allow = object({
        tcp  = optional(list(string), [])
        udp  = optional(list(string), [])
        icmp = optional(bool, false)
        any  = optional(bool, false)
      })
      why = string
    })), {})
    outbound = optional(map(object({
      from = optional(string, "")
      to   = string
      allow = object({
        tcp  = optional(list(string), [])
        udp  = optional(list(string), [])
        icmp = optional(bool, false)
        any  = optional(bool, false)
      })
      why = string
    })), {})
  }))
  default     = {}
  description = <<-EOT
    What may enter and leave each network, keyed by network and then by a name for the flow.

    `inbound` is what others may reach on the network. `from` lists sources: a host ("<network>/<name>"),
    a tag, a whole network, "internet", or a name from `firewall.address_lists`. `to` is a host or tag
    on this network.

    `outbound` is what the network may reach that isn't another network: `to` is "internet", "router"
    or a name from `firewall.address_lists`. `from` narrows it to one host or tag on this network.
    Traffic to another network is an inbound flow there, so every flow has exactly one place.

    `allow` lists ports or port ranges per protocol, or ["any"]; `any = true` allows everything. Flows
    can't override a drop from `firewall.filter_rules`.
  EOT

  validation {
    condition = length(var.flows) == 0 || length(distinct(concat(["internet", "router"], keys(var.inventory.hosts), keys(var.inventory.tags), keys(var.firewall.address_lists)))) == (
      2 + length(var.inventory.hosts) + length(var.inventory.tags) + length(var.firewall.address_lists)
    )
    error_message = "Networks, tags and address lists share one namespace, together with \"internet\" and \"router\", so each name can only be used once."
  }

  validation {
    condition     = length(setsubtract(keys(var.flows), keys(var.inventory.hosts))) == 0
    error_message = "Flows are grouped by network, and these aren't in the inventory: ${join(", ", setsubtract(keys(var.flows), keys(var.inventory.hosts)))}."
  }

  validation {
    condition = alltrue(flatten([
      for network, flows in var.flows : [
        for flow in values(flows.inbound) : length(flow.from) > 0 && alltrue([
          # Traffic within a network doesn't pass the router, so a source has to be somewhere else
          for source in flow.from : length(try(local.flow_sources[source], [])) > 0 && !contains(try(local.flow_sources[source][*].interface, []), network)
        ])
      ]
    ]))
    error_message = "Each inbound flow needs at least one source, and each has to be a host (\"<network>/<name>\"), a tag in use, a network, \"internet\" or an address list, outside the network the flow is for."
  }

  validation {
    condition = alltrue(flatten([
      for network, flows in var.flows : [
        for flow in values(flows.inbound) : flow.to != "" && can(local.flow_members[network][flow.to])
      ]
    ]))
    error_message = "The destination of an inbound flow has to be a host or a tag on the network the flow is for."
  }

  validation {
    condition = alltrue(flatten([
      for network, flows in var.flows : [
        for flow in values(flows.outbound) : can(local.flow_members[network][flow.from])
      ]
    ]))
    error_message = "The source of an outbound flow has to be a host or a tag on the network the flow is for, or left out for all of it."
  }

  validation {
    condition = alltrue(flatten([
      for flows in values(var.flows) : [for flow in values(flows.outbound) : can(local.flow_exits[flow.to])]
    ]))
    error_message = "An outbound flow goes to \"internet\", \"router\" or an address list. What may reach another network is an inbound flow of that network."
  }

  validation {
    condition = alltrue(flatten([
      for flows in values(var.flows) : [
        for allow in concat(values(flows.inbound)[*].allow, values(flows.outbound)[*].allow) :
        allow.any != (allow.icmp || length(concat(allow.tcp, allow.udp)) > 0)
      ]
    ]))
    error_message = "Each flow has to allow something: either `any = true`, or some of `tcp`, `udp` and `icmp`."
  }

  validation {
    condition = alltrue(flatten([
      for flows in values(var.flows) : [
        for allow in concat(values(flows.inbound)[*].allow, values(flows.outbound)[*].allow) : [
          for ports in [allow.tcp, allow.udp] :
          ports == tolist(["any"]) || alltrue([for port in ports : can(regex("^[0-9]+(-[0-9]+)?$", port))])
        ]
      ]
    ]))
    error_message = "Ports have to be numbers or ranges like \"8080-8084\", or [\"any\"] alone."
  }

  validation {
    condition = alltrue(flatten([
      for flows in values(var.flows) : [
        for why in concat(values(flows.inbound)[*].why, values(flows.outbound)[*].why) : trimspace(why) != ""
      ]
    ]))
    error_message = "Each flow has to say why it exists."
  }
}

variable "firewall" {
  type = object({
    address_lists = optional(map(object({
      comment   = optional(string, "")
      addresses = list(string)
    })), {})
    interface_lists = optional(map(object({
      comment    = optional(string, "")
      interfaces = list(string)
    })), {})
    nat_rules = optional(map(object({
      chain              = string
      action             = string
      order              = number
      comment            = optional(string)
      connection_rate    = optional(string)
      src_address        = optional(string)
      dst_address        = optional(string)
      src_address_list   = optional(string)
      dst_address_list   = optional(string)
      src_port           = optional(string)
      dst_port           = optional(string)
      protocol           = optional(string)
      in_interface       = optional(string)
      out_interface      = optional(string)
      in_interface_list  = optional(string)
      out_interface_list = optional(string)
      to_addresses       = optional(string)
      to_ports           = optional(string)
      log                = optional(bool)
      log_prefix         = optional(string)
    })), {})
    filter_rules = optional(map(object({
      chain              = string
      action             = string
      order              = number
      comment            = optional(string)
      connection_state   = optional(string)
      src_address        = optional(string)
      dst_address        = optional(string)
      src_address_list   = optional(string)
      dst_address_list   = optional(string)
      src_port           = optional(string)
      dst_port           = optional(string)
      protocol           = optional(string)
      in_interface       = optional(string)
      out_interface      = optional(string)
      in_interface_list  = optional(string)
      out_interface_list = optional(string)
      hw_offload         = optional(bool)
      log                = optional(bool)
      log_prefix         = optional(string)
      jump_target        = optional(string)
    })), {})
  })
  default     = {}
  description = "Firewall config, keyed by list or rule name. Rules are evaluated by `order`, lowest first. `comment` defaults to the rule's name. Traffic that is simply allowed belongs in `flows`."

  validation {
    condition     = alltrue([for r in values(var.firewall.nat_rules) : contains(["srcnat", "dstnat"], r.chain)])
    error_message = "NAT rule chain must be one of: srcnat, dstnat."
  }

  validation {
    condition     = alltrue([for r in values(var.firewall.filter_rules) : contains(["input", "forward", "output"], r.chain)])
    error_message = "Filter rule chain must be one of: input, forward, output."
  }

  # Rules are sorted by a four-digit number
  validation {
    condition     = alltrue([for order in concat(values(var.firewall.nat_rules)[*].order, values(var.firewall.filter_rules)[*].order) : order >= 0 && order <= 9999 && floor(order) == order])
    error_message = "Rule order must be a whole number from 0 to 9999."
  }

  validation {
    condition = alltrue([
      for rules in [values(var.firewall.nat_rules)[*], values(var.firewall.filter_rules)[*]] :
      length(distinct([for rule in rules : "${rule.chain}/${rule.order}"])) == length(rules)
    ])
    error_message = "Two rules in the same chain can't have the same order."
  }

  # A drop placed after the flows would not stop them, and nothing after the final drop is ever reached
  validation {
    condition = alltrue([
      for chain in ["input", "forward", "output"] :
      length([for rule in values(var.firewall.filter_rules) : rule if rule.chain == chain && rule.order >= local.flow_order]) <= 1
    ]) && alltrue([for rule in values(var.firewall.filter_rules) : rule.order < local.flow_order || (rule.order > local.flow_order && rule.action == "drop")])
    error_message = "Filter rules need an order below ${local.flow_order}, where the flows are. Only the final drop of each chain goes above it."
  }

  validation {
    condition = length(setsubtract(
      [for list in flatten([for rule in concat(values(var.firewall.nat_rules)[*], values(var.firewall.filter_rules)[*]) : [rule.src_address_list, rule.dst_address_list]]) : trimprefix(list, "!") if list != null],
      concat(keys(var.firewall.address_lists), keys(var.inventory.tags)),
    )) == 0
    error_message = "A rule uses an address list that is neither in `address_lists` nor an inventory tag."
  }

  validation {
    condition = length(setsubtract(
      [for list in flatten([for rule in concat(values(var.firewall.nat_rules)[*], values(var.firewall.filter_rules)[*]) : [rule.in_interface_list, rule.out_interface_list]]) : trimprefix(list, "!") if list != null],
      concat(keys(var.firewall.interface_lists), ["all", "dynamic", "none", "static"]),
    )) == 0
    error_message = "A rule uses an interface list that isn't in `interface_lists`."
  }
}
