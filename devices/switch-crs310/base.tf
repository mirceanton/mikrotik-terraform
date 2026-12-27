# =================================================================================================
# Rack switch
# =================================================================================================
locals {
  all_vlans                = [for v in var.base.vlans : v.name]
  all_but_management_vlans = [for v in var.base.vlans : v.name if v.name != "Management"]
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
    "ether1" = {}
    "ether2" = { comment = "Living Room", tagged = local.all_vlans }
    "ether3" = { comment = "Zimaboard L", untagged = var.base.vlans.Utils.name }
    "ether4" = { comment = "Sploinkhole", untagged = var.base.vlans.Trusted.name }
    "ether5" = { comment = "Zimaboard R", untagged = var.base.vlans.Utils.name }
    "ether6" = {}
    "ether7" = { comment = "ASUS PN64", untagged = var.base.vlans.Services.name }
    "ether8" = { comment = "NAS 10g", untagged = var.base.vlans.Storage.name }
    "sfp-sfpplus1" = {
      comment  = "RB5009"
      untagged = var.base.vlans.Management.name
      tagged   = local.all_but_management_vlans
    }
    "sfp-sfpplus2" = { comment = "NAS 10g", untagged = var.base.vlans.Storage.name }
  }
}
