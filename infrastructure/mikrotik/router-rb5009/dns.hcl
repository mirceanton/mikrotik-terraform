# =================================================================================================
# DNS server. Records for static DHCP leases come from network.hcl; this is everything else.
# =================================================================================================
locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

inputs = {
  dns = {
    upstream_servers = [local.net.external.dns_resolvers.cloudflare[0], local.net.external.dns_resolvers.google[0]]
    adlist_url       = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"

    static_records = {
      "bomkprinter.home.mirceanton.com" = { cname = "bomkprinter.utrst.h.mirceanton.com", type = "CNAME", comment = "Bomk Printer" }
    }
  }
}
