include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

terraform {
  source = "${dirname(find_in_parent_folders("globals.hcl"))}/modules/logging"
}

inputs = {
  remote      = "10.0.20.21" # admin-ops: victoria-logs syslog service (metallb pool)
  src_address = "10.0.20.1"  # the only router address its network policy lets in
}
