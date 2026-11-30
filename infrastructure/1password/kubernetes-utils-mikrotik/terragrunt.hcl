include "root" { path = find_in_parent_folders("root.hcl") }
dependency "router-rb5009" { config_path = find_in_parent_folders("mikrotik/router-rb5009") }
dependency "switch-hex" { config_path = find_in_parent_folders("mikrotik/switch-hex") }
dependency "ap-capxl" { config_path = find_in_parent_folders("mikrotik/ap-capxl") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-1password.git//modules/1password-item?ref=v0.1.1"
}

inputs = {
  vault_name = basename(get_terragrunt_dir())
  notes      = "Managed by Terraform in mirceanton/mikrotik-terraform."

  # Credentials read by external-dns and the monitoring exporter on utils.
  secrets = merge(
    { for user, pass in dependency.router-rb5009.outputs.user_passwords : "RB5009 - external-dns" => { category = "login", username = user, password = pass } if user == "external-dns-utils" },
    { for user, pass in dependency.router-rb5009.outputs.user_passwords : "RB5009 - metrics" => { category = "login", username = user, password = pass } if user == "metrics" },
    { for user, pass in dependency.switch-hex.outputs.user_passwords : "HEX - metrics" => { category = "login", username = user, password = pass } if user == "metrics" },
    { for user, pass in dependency.ap-capxl.outputs.user_passwords : "CAPXL - metrics" => { category = "login", username = user, password = pass } if user == "metrics" },
  )
}
