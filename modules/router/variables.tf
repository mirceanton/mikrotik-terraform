variable "base" {
  type        = any
  description = "Inputs for the base module, as an object (see modules/base/variables.tf)."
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
    static_records   = optional(any, {})
  })
  description = "DNS server settings. `static_records` is the `static_dns` input of the dns-server module."
}

variable "wifi" {
  type = object({
    country          = string
    upgrade_policy   = optional(string, "none")
    channel_settings = optional(any, {})
    networks         = any
  })
  description = "WiFi settings. `channel_settings` and `networks` are the `channel_settings` and `wifi_networks` inputs of the capsman module."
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
    address_lists   = optional(any, {})
    interface_lists = optional(any, {})
    nat_rules       = optional(any, {})
    filter_rules    = optional(any, {})
  })
  description = "Inputs of the firewall module (see modules/firewall/variables.tf)."
}
