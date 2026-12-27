# =================================================================================================
# WiFi networks, pushed to the access point through CAPsMAN
# =================================================================================================
locals {
  globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals
}

inputs = {
  wifi = {
    country        = "Romania"
    upgrade_policy = "suggest-same-version"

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

    networks = {
      home-5ghz = {
        ssid    = "badoink-5ghz"
        band    = "5ghz-ax"
        vlan_id = local.globals.vlans.Untrusted.vlan_id
      }
      home-2ghz = {
        ssid    = "badoink-2ghz"
        band    = "2ghz-ax"
        vlan_id = local.globals.vlans.Untrusted.vlan_id
      }

      guest = {
        ssid             = "badoink-guest"
        band             = "2ghz-ax"
        vlan_id          = local.globals.vlans.Guest.vlan_id
        client_isolation = true
      }
    }
  }

  wifi_passphrases = {
    home-5ghz = get_env("WIFI_PASSPHRASE_HOME_5GHZ")
    home-2ghz = get_env("WIFI_PASSPHRASE_HOME_2GHZ")
    guest     = get_env("WIFI_PASSPHRASE_GUEST")
  }
}
