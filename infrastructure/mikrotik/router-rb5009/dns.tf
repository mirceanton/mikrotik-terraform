# =================================================================================================
# DNS server. Records for static DHCP leases come from dhcp.tf; this is everything else.
# =================================================================================================
module "dns" {
  source = "../../../modules/dns-server"

  upstream_dns = ["1.1.1.1", "8.8.8.8"]
  adlist_url   = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"

  static_dns = {
    "bomkprinter.home.mirceanton.com" = { cname = "bomkprinter.utrst.h.mirceanton.com", type = "CNAME", comment = "Bomk Printer" }
    "nas.svc.h.mirceanton.com"        = { address = "10.255.255.245", type = "A", ttl = "5m", match_subdomain = true, comment = "TrueNAS apps (traefik)" }
  }

  # The router downloads the ad list, so it needs internet first
  depends_on = [routeros_interface_pppoe_client.wan]
}
