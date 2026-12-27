# =================================================================================================
# WiFi networks, pushed to the access point through CAPsMAN
# =================================================================================================
module "capsman" {
  source = "../../../modules/capsman"

  country            = "Romania"
  capsman_interfaces = ["all"]
  upgrade_policy     = "suggest-same-version"

  channel_settings = {
    "5ghz-ax" = {
      skip_dfs_channels = "all"
      frequency         = ["5180", "5200", "5220", "5240"] # UNII-1: Channels 36, 40, 44, 48 (non-DFS)
      width             = "20/40mhz"
    }
    "2ghz-ax" = {
      frequency = ["2437"] # Channel 6
      width     = "20mhz"
    }
  }

  wifi_networks = {
    home-5ghz = {
      ssid    = "badoink-5ghz"
      band    = "5ghz-ax"
      vlan_id = module.base.vlan_ids["Untrusted"]
    }
    home-2ghz = {
      ssid    = "badoink-2ghz"
      band    = "2ghz-ax"
      vlan_id = module.base.vlan_ids["Untrusted"]
    }

    guest = {
      ssid             = "badoink-guest"
      band             = "2ghz-ax"
      vlan_id          = module.base.vlan_ids["Guest"]
      client_isolation = true
    }
  }
}
