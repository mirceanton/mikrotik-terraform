# =================================================================================================
# DNS server. Records for static DHCP leases are created by the dhcp-server submodule.
# =================================================================================================
resource "routeros_ip_dns" "server" {
  allow_remote_requests = true
  servers               = var.dns.upstream_servers
  cache_size            = 8192
  cache_max_ttl         = "1d"
}

resource "routeros_ip_dns_adlist" "adlist" {
  count = var.dns.adlist_url != null ? 1 : 0

  url        = var.dns.adlist_url
  ssl_verify = false

  # The router downloads the list, so it needs DNS and internet first
  depends_on = [routeros_ip_dns.server, routeros_interface_pppoe_client.wan]
}

resource "routeros_ip_dns_record" "static" {
  for_each = var.dns.static_records

  name            = each.key
  type            = each.value.type
  address         = each.value.address
  cname           = each.value.cname
  mx_exchange     = each.value.mx_exchange
  mx_preference   = each.value.mx_preference
  srv_port        = each.value.srv_port
  srv_target      = each.value.srv_target
  srv_priority    = each.value.srv_priority
  srv_weight      = each.value.srv_weight
  text            = each.value.text
  ttl             = each.value.ttl
  match_subdomain = each.value.match_subdomain
  disabled        = each.value.disabled
  comment         = each.value.comment
}
