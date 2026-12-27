include "root" { path = find_in_parent_folders("root.hcl") }
include "device" {
  path   = find_in_parent_folders("device.hcl")
  expose = true
}

dependencies {
  paths = [find_in_parent_folders("mikrotik/switch-crs310")]
}

locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
}

terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules/base"
}

inputs = merge(include.device.locals.base, {
  ethernet_interfaces = {
    "ether1" = { comment = "Rack Downlink", tagged = local.globals.all_vlans }
    "ether2" = { comment = "Zigbee Dongle", untagged = local.globals.vlans.Management.name }
    "ether3" = { comment = "Living Room Pi", untagged = local.globals.vlans.Untrusted.name }
    "ether4" = { comment = "CRS310 Uplink", tagged = local.globals.all_vlans }
    "ether5" = { comment = "Gaming PC", untagged = local.globals.vlans.Untrusted.name }
  }
})
