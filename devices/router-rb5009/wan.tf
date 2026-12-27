# =================================================================================================
# Internet uplink and dynamic DNS
# =================================================================================================
resource "routeros_interface_pppoe_client" "wan" {
  name              = "PPPoE-Digi"
  comment           = "Digi PPPoE Client"
  interface         = local.wan_port
  user              = var.pppoe_username
  password          = var.pppoe_password
  profile           = "default"
  add_default_route = true
  use_peer_dns      = false
  disabled          = false

  depends_on = [module.base]
}

# The *.sn.mynetname.net name that the Cloudflare `vpn` records point at
resource "routeros_ip_cloud" "ddns" {
  ddns_enabled         = "yes"
  ddns_update_interval = "1m"
  back_to_home_vpn     = "revoked-and-disabled"
  update_time          = false

  depends_on = [routeros_interface_pppoe_client.wan]
}

resource "routeros_ip_cloud_advanced" "ddns" {
  use_local_address = false

  depends_on = [routeros_interface_pppoe_client.wan]
}
