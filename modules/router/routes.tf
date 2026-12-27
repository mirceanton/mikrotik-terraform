# =================================================================================================
# Static routes
# =================================================================================================
resource "routeros_ip_route" "static" {
  for_each = var.static_routes

  dst_address = each.value.dst_address
  gateway     = each.value.gateway
  comment     = coalesce(each.value.comment, "Managed by Terraform - ${each.key}")
  disabled    = false
  blackhole   = false

  # A gateway can be the name of one of these interfaces
  depends_on = [routeros_interface_pppoe_client.wan, routeros_interface_wireguard.server]
}
