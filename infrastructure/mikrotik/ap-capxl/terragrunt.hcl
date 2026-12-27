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
    "ether1" = {
      comment  = "RB5009 Uplink"
      untagged = local.globals.vlans.Management.name
      tagged   = [local.globals.vlans.Untrusted.name, local.globals.vlans.Guest.name]
    }
    "ether2" = {}
  }
})
