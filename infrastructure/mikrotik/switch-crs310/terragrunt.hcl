include "root" { path = find_in_parent_folders("root.hcl") }
include "device" {
  path   = find_in_parent_folders("device.hcl")
  expose = true
}

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules/base"
}

inputs = merge(include.device.locals.base, {
  ethernet_interfaces = {
    "ether1" = {}
    "ether2" = { comment = "Living Room", tagged = local.globals.all_vlans }
    "ether3" = { comment = "Zimaboard L", untagged = local.globals.vlans.Utils.name }
    "ether4" = { comment = "Sploinkhole", untagged = local.globals.vlans.Trusted.name }
    "ether5" = { comment = "Zimaboard R", untagged = local.globals.vlans.Utils.name }
    "ether6" = {}
    "ether7" = { comment = "ASUS PN64", untagged = local.globals.vlans.Services.name }
    "ether8" = { comment = "NAS 10g", untagged = local.globals.vlans.Storage.name }
    "sfp-sfpplus1" = {
      comment  = "RB5009"
      untagged = local.globals.vlans.Management.name
      tagged   = local.globals.all_but_management_vlans
    }
    "sfp-sfpplus2" = { comment = "NAS 10g", untagged = local.globals.vlans.Storage.name }
  }
})
