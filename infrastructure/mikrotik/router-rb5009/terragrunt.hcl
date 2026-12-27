# The whole router is one plain OpenTofu root: the .tf files next to this one, one state.
# There is deliberately no `terraform { source }`, so the values live in the .tf files and removing
# something from them destroys it. Terragrunt only adds the backend, the provider and these inputs.
include "root" { path = find_in_parent_folders("root.hcl") }
include "device" {
  path   = find_in_parent_folders("device.hcl")
  expose = true
}

inputs = {
  base           = include.device.locals.base
  pppoe_username = get_env("PPPOE_USERNAME")
  pppoe_password = get_env("PPPOE_PASSWORD")
}
