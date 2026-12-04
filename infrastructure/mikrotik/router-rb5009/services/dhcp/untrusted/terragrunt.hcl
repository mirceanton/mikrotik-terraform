include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }
include "dhcp" { path = find_in_parent_folders("dhcp.hcl") }

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/dhcp-server?ref=v0.4.0"
}

inputs = {
  interface   = "Untrusted"
  address     = "192.168.42.1/24"
  network     = "192.168.42.0/24"
  gateway     = "192.168.42.1"
  dhcp_pool   = ["192.168.42.100-192.168.42.199"]
  dns_servers = ["192.168.42.1"]
  domain      = "utrst.h.mirceanton.com"

  static_leases = {
    "192.168.42.69"  = { name = "mirkdesk-pi", mac = "E4:5F:01:03:61:34" }
    "192.168.42.70"  = { name = "livingroom-pi", mac = "DC:A6:32:37:D3:DC" }
    "192.168.42.180" = { name = "bomkprinter", mac = "58:05:D9:3C:0A:C1" }
    "192.168.42.181" = { name = "bambu-printer", mac = "9C:04:B6:2C:E8:F6" }
    "192.168.42.201" = { name = "gaming-pc", mac = "74:56:3C:9E:BF:1A" }
    "192.168.42.250" = { name = "smart-tv", mac = "4C:6B:B8:86:2E:E8" }
    "192.168.42.251" = { name = "dehumidifier", mac = "38:1F:8D:A0:15:B7" }
  }
}
