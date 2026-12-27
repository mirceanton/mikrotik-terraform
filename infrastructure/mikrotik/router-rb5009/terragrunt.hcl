include "root" { path = find_in_parent_folders("root.hcl") }
include "device" {
  path   = find_in_parent_folders("device.hcl")
  expose = true
}

# Each of these sets the inputs for one part of the router
include "wan" { path = "./wan.hcl" }
include "dhcp" { path = "./dhcp.hcl" }
include "dns" { path = "./dns.hcl" }
include "firewall" { path = "./firewall.hcl" }
include "wifi" { path = "./wifi.hcl" }
include "wireguard" { path = "./wireguard.hcl" }

locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
}

# The double slash makes Terragrunt copy all of modules/, as `router` uses the modules next to it
terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules//router"
}

inputs = {
  # Same inputs as a switch gives the base module
  base = merge(include.device.locals.base, {
    syslog = {
      remote      = local.globals.syslog_server
      src_address = "10.0.20.1" # its address on the Utils VLAN, where the syslog server is
    }

    users = merge(include.device.locals.base.users, {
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
    groups = merge(include.device.locals.base.groups, {
      external-dns = {
        policies = ["read", "write", "api", "rest-api"]
        comment  = "External DNS group"
      }
    })

    ethernet_interfaces = {
      "sfp-sfpplus1" = { comment = "CRS310", untagged = local.globals.vlans.Management.name, tagged = local.globals.all_but_management_vlans }
      "ether1"       = {}
      "ether2"       = { comment = "NAS BMC", untagged = local.globals.vlans.Management.name }
      "ether3"       = { comment = "Comet X", untagged = local.globals.vlans.Management.name }
      "ether4"       = { comment = "NAS eno1 (mgmt)", untagged = local.globals.vlans.Management.name }
      "ether5"       = { comment = "cAP XL", untagged = local.globals.vlans.Management.name, tagged = [local.globals.vlans.Untrusted.name, local.globals.vlans.Guest.name] }
      "ether6"       = { comment = "NAS eno2 (Storage backup)", untagged = local.globals.vlans.Storage.name }
      "ether7"       = { comment = "Lenovo Tiny", untagged = local.globals.vlans.DMZ.name }
      "ether8"       = { comment = "Digi Uplink", bridge_port = false } # used in wan.hcl
    }
  })
}
