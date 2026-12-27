include "root" { path = find_in_parent_folders("root.hcl") }
dependency "router-rb5009" { config_path = find_in_parent_folders("mikrotik/router-rb5009") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-1password.git//modules/1password-item?ref=v0.1.1"
}

inputs = {
  vault_name = basename(get_terragrunt_dir())
  notes      = "Managed by Terraform in mirceanton/mikrotik-terraform."
  secrets = merge(
    { "Homelab - WireGuard" = { category = "login", username = dependency.router-rb5009.outputs.wireguard_server.public_key, password = dependency.router-rb5009.outputs.wireguard_server.private_key } },
    { for name, keys in dependency.router-rb5009.outputs.wireguard_peers : "WireGuard - ${name}" => { category = "login", username = keys.public_key, password = keys.private_key } },
  )
}
