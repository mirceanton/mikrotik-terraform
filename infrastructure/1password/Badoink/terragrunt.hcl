include "root" { path = find_in_parent_folders("root.hcl") }
dependency "router-rb5009" { config_path = find_in_parent_folders("mikrotik/router-rb5009") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-1password.git//modules/1password-item?ref=v0.1.1"
}

inputs = {
  vault_name = basename(get_terragrunt_dir())
  notes      = "Managed by Terraform in mirceanton/mikrotik-terraform."
  secrets = {
    "WiFi - Badoink 5Ghz" = {
      category = "password"
      password = dependency.router-rb5009.outputs.wifi_passphrases["home-5ghz"]
    }
    "WiFi - Badoink 2Ghz" = {
      category = "password"
      password = dependency.router-rb5009.outputs.wifi_passphrases["home-2ghz"]
    }
    "WiFi - Guest" = {
      category = "password"
      password = dependency.router-rb5009.outputs.wifi_passphrases["guest"]
    }
  }
}
