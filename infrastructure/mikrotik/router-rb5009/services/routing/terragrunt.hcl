include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

terraform {
  source = "${dirname(find_in_parent_folders("globals.hcl"))}/modules/routing"
}

inputs = {
  static_routes = {
    "ashome-via-vpn" = {
      dst_address = "192.168.10.0/24"
      gateway     = "wg1"
      comment     = "AS Home over WireGuard"
    }
  }
}
