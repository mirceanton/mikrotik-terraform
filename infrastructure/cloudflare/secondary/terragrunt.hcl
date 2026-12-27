include "root" { path = find_in_parent_folders("root.hcl") }
dependency "router-rb5009" { config_path = find_in_parent_folders("mikrotik/router-rb5009") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-cloudflare.git//modules/cloudflare-dns?ref=v0.1.1"
}

inputs = {
  zone_name = "mirceaanton.com"
  comment   = "Managed by Terraform in mirceanton/mikrotik-terraform."
  records = {
    "vpn" = {
      type    = "CNAME"
      content = dependency.router-rb5009.outputs.ddns_name
    }
  }
}
