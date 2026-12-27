# =================================================================================================
# Living room switch
# =================================================================================================
locals {
  all_vlans = [for v in var.base.vlans : v.name]
}

module "base" {
  source = "../../modules/base"

  hostname              = var.base.hostname
  timezone              = var.base.timezone
  ntp_servers           = var.base.ntp_servers
  disable_ipv6          = var.base.disable_ipv6
  ip_services           = var.base.ip_services
  mac_server_interfaces = var.base.mac_server_interfaces
  syslog                = var.base.syslog
  vlans                 = var.base.vlans
  users                 = var.base.users
  groups                = var.base.groups

  certificate_common_name  = var.base.certificate_common_name
  certificate_country      = var.base.certificate_country
  certificate_locality     = var.base.certificate_locality
  certificate_organization = var.base.certificate_organization
  certificate_unit         = var.base.certificate_unit

  ethernet_interfaces = {
    "ether1" = { comment = "Rack Downlink", tagged = local.all_vlans }
    "ether2" = { comment = "Zigbee Dongle", untagged = var.base.vlans.Management.name }
    "ether3" = { comment = "Living Room Pi", untagged = var.base.vlans.Untrusted.name }
    "ether4" = { comment = "CRS310 Uplink", tagged = local.all_vlans }
    "ether5" = { comment = "Gaming PC", untagged = var.base.vlans.Untrusted.name }
  }
}
