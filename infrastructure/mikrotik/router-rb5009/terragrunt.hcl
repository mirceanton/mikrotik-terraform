include "root" { path = find_in_parent_folders("root.hcl") }
include "device" { path = find_in_parent_folders("device.hcl") }

inputs = {
  pppoe_username = get_env("PPPOE_USERNAME")
  pppoe_password = get_env("PPPOE_PASSWORD")
}
