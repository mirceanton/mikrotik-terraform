# =================================================================================================
# Base device config: the same module the switches and the AP use, which everything else here builds on.
# =================================================================================================
module "base" {
  source = "../base"

  hostname              = var.base.hostname
  timezone              = var.base.timezone
  ntp_servers           = var.base.ntp_servers
  disable_ipv6          = var.base.disable_ipv6
  ip_services           = var.base.ip_services
  mac_server_interfaces = var.base.mac_server_interfaces
  syslog                = try(var.base.syslog, null)
  vlans                 = var.base.vlans
  users                 = var.base.users
  groups                = var.base.groups
  ethernet_interfaces   = var.base.ethernet_interfaces
  bond_interfaces       = try(var.base.bond_interfaces, {})

  certificate_common_name  = var.base.certificate_common_name
  certificate_country      = var.base.certificate_country
  certificate_locality     = var.base.certificate_locality
  certificate_organization = var.base.certificate_organization
  certificate_unit         = var.base.certificate_unit
}
