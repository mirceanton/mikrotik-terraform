# =================================================================================================
# Internet uplink and dynamic DNS
# =================================================================================================
resource "routeros_interface_pppoe_client" "wan" {
  name              = var.wan.name
  comment           = var.wan.comment
  interface         = var.wan.interface
  user              = var.pppoe_username
  password          = var.pppoe_password
  profile           = "default"
  add_default_route = true
  use_peer_dns      = false
  disabled          = false

  depends_on = [module.base]
}

# Gives the router its *.sn.mynetname.net name (the `ddns_name` output)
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
