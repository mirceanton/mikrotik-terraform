# Shared by every MikroTik unit: the provider, and the `base` module inputs that are the same on all
# devices. A unit's directory name picks its address from `devices` in globals.hcl, and the part
# after the dash becomes its hostname (switch-hex -> HEX).
#
# Units read the common inputs from `include.device.locals.base` and add their own ports to them.
locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
  unit    = basename(get_terragrunt_dir())
  address = local.globals.devices[local.unit]

  base = {
    hostname                 = upper(split("-", local.unit)[1])
    certificate_common_name  = local.address
    certificate_country      = local.globals.certificate_country
    certificate_locality     = local.globals.certificate_locality
    certificate_organization = local.globals.certificate_organization
    certificate_unit         = local.globals.certificate_unit
    disable_ipv6             = local.globals.disable_ipv6
    timezone                 = local.globals.timezone
    ntp_servers              = [local.globals.cloudflare_ntp]
    ip_services              = local.globals.ip_services
    mac_server_interfaces    = local.globals.mac_server_interfaces
    users                    = local.globals.default_users
    groups                   = local.globals.default_groups
    vlans                    = local.globals.vlans

    syslog = {
      remote      = local.globals.syslog_server
      src_address = local.address
    }
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    provider "routeros" {
      hosturl  = "https://${local.address}"
      username = "${get_env("MIKROTIK_USERNAME")}"
      password = "${get_env("MIKROTIK_PASSWORD")}"
      insecure = true
    }
  EOT
}
