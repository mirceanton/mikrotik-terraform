# =================================================================================================
# Base device config: the same module the switches and the AP use, plus what only the router needs.
# =================================================================================================
locals {
  # VLAN interface names, read from the base module so that anything using one is created after the
  # VLAN and destroyed before it.
  vlan = { for name, vlan in module.base.vlan_interfaces : name => vlan.name }

  all_but_management_vlans = [for v in var.base.vlans : v.name if v.name != "Management"]

  wan_port = "ether8"
}

module "base" {
  source = "../../modules/base"

  hostname              = var.base.hostname
  timezone              = var.base.timezone
  ntp_servers           = var.base.ntp_servers
  disable_ipv6          = var.base.disable_ipv6
  ip_services           = var.base.ip_services
  mac_server_interfaces = var.base.mac_server_interfaces
  vlans                 = var.base.vlans

  certificate_common_name  = var.base.certificate_common_name
  certificate_country      = var.base.certificate_country
  certificate_locality     = var.base.certificate_locality
  certificate_organization = var.base.certificate_organization
  certificate_unit         = var.base.certificate_unit

  syslog = {
    remote      = var.base.syslog.remote
    src_address = "10.0.20.1" # its address on the Utils VLAN, where the syslog server is
  }

  users = merge(var.base.users, {
    external-dns = {
      group              = "external-dns"
      comment            = "External DNS user"
      inactivity_policy  = "logout"
      inactivity_timeout = "00:02:00"
    }
    external-dns-utils = {
      group              = "external-dns"
      comment            = "External DNS user for the utils cluster"
      address            = "10.0.20.10/32"
      inactivity_policy  = "logout"
      inactivity_timeout = "00:02:00"
    }
  })
  groups = merge(var.base.groups, {
    external-dns = {
      policies = ["read", "write", "api", "rest-api"]
      comment  = "External DNS group"
    }
  })

  ethernet_interfaces = {
    "sfp-sfpplus1" = { comment = "CRS310", untagged = var.base.vlans.Management.name, tagged = local.all_but_management_vlans }
    "ether1"       = {}
    "ether2"       = { comment = "NAS BMC", untagged = var.base.vlans.Management.name }
    "ether3"       = { comment = "Comet X", untagged = var.base.vlans.Management.name }
    "ether4"       = { comment = "NAS eno1 (mgmt)", untagged = var.base.vlans.Management.name }
    "ether5"       = { comment = "cAP XL", untagged = var.base.vlans.Management.name, tagged = [var.base.vlans.Untrusted.name, var.base.vlans.Guest.name] }
    "ether6"       = { comment = "NAS eno2 (Storage backup)", untagged = var.base.vlans.Storage.name }
    "ether7"       = { comment = "Lenovo Tiny", untagged = var.base.vlans.DMZ.name }

    (local.wan_port) = { comment = "Digi Uplink", bridge_port = false }
  }
}
