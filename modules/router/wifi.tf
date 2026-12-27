# =================================================================================================
# WiFi networks, pushed to the access points through CAPsMAN
# =================================================================================================
module "capsman" {
  source = "../capsman"

  country          = var.wifi.country
  upgrade_policy   = var.wifi.upgrade_policy
  channel_settings = var.wifi.channel_settings
  wifi_networks    = var.wifi.networks

  depends_on = [module.base]
}
