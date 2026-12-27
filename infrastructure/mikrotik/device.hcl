# Shared by every MikroTik unit. A unit is a thin layer over the OpenTofu code of the same name in
# devices/: this file adds the source, the provider, and the settings that all devices have in common.
#
# The unit's directory name also picks its address from `devices` in globals.hcl, and the part after
# the dash becomes its hostname (switch-hex -> HEX).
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

# The double slash makes Terragrunt copy the whole repo, as devices/ uses the modules in modules/
terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}//devices/${local.unit}"
}

inputs = {
  base = local.base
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
