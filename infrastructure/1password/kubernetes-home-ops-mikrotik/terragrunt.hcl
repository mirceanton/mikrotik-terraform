include "root" { path = find_in_parent_folders("root.hcl") }
dependency "switch-hex" { config_path = find_in_parent_folders("mikrotik/switch-hex") }
dependency "router-rb5009" { config_path = find_in_parent_folders("mikrotik/router-rb5009") }
dependency "ap-capxl" { config_path = find_in_parent_folders("mikrotik/ap-capxl") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-1password.git//modules/1password-item?ref=v0.1.1"
}

inputs = {
  vault_name = basename(get_terragrunt_dir())
  notes      = "Managed by Terraform in mirceanton/mikrotik-terraform."
  #? Only the logins the home cluster's ExternalSecrets read, under the item names they already use.
  secrets = merge(
    { for user, pass in dependency.router-rb5009.outputs.user_passwords : "RB5009 - external-dns" => { category = "login", username = user, password = pass } if user == "external-dns-home" },
    { for user, pass in dependency.router-rb5009.outputs.user_passwords : "RB5009 - ${user}" => { category = "login", username = user, password = pass } if contains(["metrics", "mcp-readonly"], user) },
    { for user, pass in dependency.switch-hex.outputs.user_passwords : "HEX - ${user}" => { category = "login", username = user, password = pass } if contains(["metrics", "mcp-readonly"], user) },
    { for user, pass in dependency.ap-capxl.outputs.user_passwords : "CAPXL - ${user}" => { category = "login", username = user, password = pass } if contains(["metrics", "mcp-readonly"], user) },
  )
}
