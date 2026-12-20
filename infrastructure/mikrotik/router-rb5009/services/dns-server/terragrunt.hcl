include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("services/pppoe-client")]
}

locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
}

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/dns-server?ref=v0.4.0"
}

inputs = {
  upstream_dns = [local.net.external.dns_resolvers.cloudflare[0], local.net.external.dns_resolvers.google[0]]
  adlist_url   = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"

  static_dns = {
    "bomkprinter.home.mirceanton.com" = { cname = "bomkprinter.utrst.h.mirceanton.com", type = "CNAME", comment = "Bomk Printer" }
    "nas.svc.h.mirceanton.com"        = { address = local.net.hosts.Storage.nas.ip, type = "A", ttl = "5m", match_subdomain = true, comment = "TrueNAS apps (traefik)" }
  }
}
