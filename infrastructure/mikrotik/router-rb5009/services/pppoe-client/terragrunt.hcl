include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("services/firewall")]
}

terraform {
  source = "${dirname(find_in_parent_folders("globals.hcl"))}/modules/pppoe-client"
}

inputs = {
  interface = "ether8" #TODO: i dont like that this is a hardcoded reference...
  name      = "PPPoE-Digi"
  comment   = "Digi PPPoE Client"
  username  = get_env("PPPOE_USERNAME")
  password  = get_env("PPPOE_PASSWORD")
}
