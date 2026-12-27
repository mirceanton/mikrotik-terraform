# =================================================================================================
# Access point. Its WiFi config comes from CAPsMAN on the router (router-rb5009/wifi.tf).
# =================================================================================================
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
    "ether1" = {
      comment  = "RB5009 Uplink"
      untagged = var.base.vlans.Management.name
      tagged   = [var.base.vlans.Untrusted.name, var.base.vlans.Guest.name]
    }
    "ether2" = {}
  }
}
