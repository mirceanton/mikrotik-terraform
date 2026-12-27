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
    dns_servers = optional(list(string))
    static_leases = optional(map(object({
      name              = string
      mac               = string
      create_dns_record = optional(bool)
      match_subdomain   = optional(bool)
    })), {})
  }))
  default     = {}
  description = "Map of VLAN names to their DHCP server. The router takes the first address of `network` and is the gateway, and also the DNS server unless `dns_servers` is set."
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
  description = "Firewall config, keyed by list or rule name. Rules are evaluated by `order`, lowest first. `comment` defaults to the rule's name."

  validation {
    condition     = alltrue([for r in values(var.firewall.nat_rules) : contains(["srcnat", "dstnat"], r.chain)])
    error_message = "NAT rule chain must be one of: srcnat, dstnat."
  }

  validation {
    condition     = alltrue([for r in values(var.firewall.filter_rules) : contains(["input", "forward", "output"], r.chain)])
    error_message = "Filter rule chain must be one of: input, forward, output."
  }

  validation {
    condition     = alltrue([for order in concat(values(var.firewall.nat_rules)[*].order, values(var.firewall.filter_rules)[*].order) : order >= 0])
    error_message = "Rule order must be a non-negative number."
  }
}
