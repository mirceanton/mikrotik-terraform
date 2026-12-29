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
include "flows" { path = "./flows.hcl" }
include "wifi" { path = "./wifi.hcl" }
include "wireguard" { path = "./wireguard.hcl" }

locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
  net     = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

# The double slash makes Terragrunt copy all of modules/, as `router` uses `base`
terraform {
  source = "${dirname(find_in_parent_folders("root.hcl"))}/modules//router"
}

# RouterOS creates `admin` itself, always with this ID, so it can only be adopted
generate "import" {
  path      = "import.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    import {
      to = routeros_system_user.factory_admin
      id = "*1"
    }
  EOT
}

inputs = {
  # Same inputs as a switch gives the base module
  base = merge(include.device.locals.base, {

    groups = merge(include.device.locals.base.groups, {
      external-dns = {
        policies = ["read", "write", "api", "rest-api"]
        comment  = "External DNS group"
      }
    })

    users = merge(include.device.locals.base.users, {
      # Only from the WireGuard peers tagged `wireguard-trusted` in network.hcl
      mircea = merge(include.device.locals.base.users.mircea, {
        address = join(",", [for ip in local.net.tagged["wireguard-trusted"] : "${ip}/32"])
      })
      external-dns-home = {
        group              = "external-dns"
        comment            = "External DNS user for the home cluster"
        address            = join(",", [for ip in local.net.tagged["home-cluster"] : "${ip}/32"])
        inactivity_policy  = "logout"
        inactivity_timeout = "00:02:00"
      }
      external-dns-utils = {
        group              = "external-dns"
        comment            = "External DNS user for the utils cluster"
        address            = join(",", [for ip in local.net.tagged["utils-cluster"] : "${ip}/32"])
        inactivity_policy  = "logout"
        inactivity_timeout = "00:02:00"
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

  neighbor_discovery_vlans = [local.globals.vlans.Management.name]
}
