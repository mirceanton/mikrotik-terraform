include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependency "wireguard_server" {
  config_path = find_in_parent_folders("wireguard/server")
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/wireguard-peers?ref=v0.4.0"
}

inputs = {
  interface = dependency.wireguard_server.outputs.name

  peers = {
    "ashome"          = { allowed_address = ["172.16.69.10/32", "192.168.10.0/24"], comment = "AS Home" }
    "mirkphone"       = { allowed_address = ["172.16.69.11/32"], comment = "Mirkphone" }
    "soarephone"      = { allowed_address = ["172.16.69.12/32"], comment = "Cristi Soare Mobil" }
    "vladputer"       = { allowed_address = ["172.16.69.13/32"], comment = "Vlad Computer" }
    "mirkbook"        = { allowed_address = ["172.16.69.14/32"], comment = "Mirk MacBook" }
    "bomkphone"       = { allowed_address = ["172.16.69.15/32"], comment = "BomkiPhone" }
    "mogavision"      = { allowed_address = ["172.16.69.16/32"], comment = "Televizor Moga" },
    "anabook"         = { allowed_address = ["172.16.69.17/32"], comment = "Ana Book" }
    "gradphone"       = { allowed_address = ["172.16.69.18/32"], comment = "Cristi Gradi Phone" }
    "anaphone"        = { allowed_address = ["172.16.69.19/32"], comment = "Ana Phone" }
    "sorinvienatv"    = { allowed_address = ["172.16.69.20/32"], comment = "Sorin TV Viena" }
    "sorinvienamobil" = { allowed_address = ["172.16.69.21/32"], comment = "Sorin Mobil Viena" }
    "soarebook"       = { allowed_address = ["172.16.69.22/32"], comment = "Cristi Soare MacBook" }
    "soarepad"        = { allowed_address = ["172.16.69.23/32"], comment = "Cristi Soare iPad" }
  }
}
