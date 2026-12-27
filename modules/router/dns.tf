# =================================================================================================
# DNS server
# =================================================================================================
module "dns" {
  source = "../dns-server"

  upstream_dns = var.dns.upstream_servers
  adlist_url   = var.dns.adlist_url
  static_dns   = var.dns.static_records

  # The router downloads the ad list, so it needs internet first
  depends_on = [routeros_interface_pppoe_client.wan]
}
