# =================================================================================================
# Firewall: address lists, interface lists and NAT. The filter rules are in firewall-rules.tf.
# =================================================================================================
locals {
  mirkphone_ip     = "172.16.69.11"
  mirkbook_ip      = "172.16.69.14"
  kubernetes_gw_ip = "10.0.10.250"
  mqtt_svc_ip      = "10.0.10.252"
  minecraft_svc_ip = "10.0.10.253"
  nas_ip           = "10.255.255.245"
  pn64_ip          = "10.0.10.10"
  zimaboard_ip     = "10.0.20.10"

  zigbee_coordinator_ip = "10.0.0.99"
  bambu_printer_ip      = "192.168.42.181"
  smart_tv_ip           = "192.168.42.250"
  gaming_pc_ip          = "192.168.42.201"
  nas_bmc_ip            = "10.0.0.10"
  nas_mgmt_ip           = "10.0.0.245"
  comet_x_ip            = "10.0.0.8"
  dehumidifier_ip       = "192.168.42.251"
}

module "firewall" {
  source = "../../../modules/firewall"

  filter_rules = local.filter_rules

  address_lists = {
    "no-internet" = {
      comment   = "Hosts that must not have internet access"
      addresses = [local.comet_x_ip, local.dehumidifier_ip]
    }
    "wireguard-trusted" = {
      comment   = "Personal WireGuard devices with trusted-level access"
      addresses = [local.mirkphone_ip, local.mirkbook_ip]
    }
    "exposed-services" = {
      comment = "Services exposed to other VLANs"
      addresses = [
        local.kubernetes_gw_ip,
        local.mqtt_svc_ip,
        local.minecraft_svc_ip,
        local.nas_ip
      ]
    }
    "home-assistant-devices" = {
      comment   = "Untrusted-VLAN devices Home Assistant (home cluster) talks to directly"
      addresses = [local.bambu_printer_ip, local.smart_tv_ip]
    }
    "mikrotik-devices" = {
      comment   = "MikroTik switches/APs managed by Terragrunt CD (REST API)"
      addresses = ["10.0.0.4", "10.0.0.5", "10.0.0.6"]
    }
    "mikrotik-metrics-targets" = {
      comment   = "MikroTik switches/APs scraped by the utils cluster"
      addresses = ["10.0.0.4", "10.0.0.5"]
    }
    "node-exporter-targets" = {
      comment   = "Hosts outside the cluster whose node-exporter (9100) the home cluster scrapes"
      addresses = ["192.168.42.69", "192.168.42.70"]
    }
  }

  interface_lists = {
    WAN = {
      comment    = "All Public-Facing Interfaces"
      interfaces = [routeros_interface_pppoe_client.wan.name]
    }
    LAN = {
      comment = "All Local Interfaces"
      interfaces = concat(
        ["bridge", routeros_interface_wireguard.server.name],
        values(local.vlan)
      )
    }

    INTERNET_ONLY = {
      comment = "VLANs with internet-only access"
      interfaces = [
        local.vlan.Guest,
        local.vlan.Untrusted,
        local.vlan.Management,
        local.vlan.Services,
        local.vlan.Utils,
        local.vlan.DMZ
      ]
    }
    NFS_CLIENTS = {
      comment = "VLANs allowed NFS access to the NAS"
      interfaces = [
        local.vlan.Services,
        local.vlan.Utils
      ]
    }
    CLIENTS = {
      comment = "VLANs allowed limited access to exposed services"
      interfaces = [local.vlan.Untrusted,
        local.vlan.Management,
        routeros_interface_wireguard.server.name
      ]
    }
  }

  nat_rules = {
    "masquerade-wan" = {
      chain              = "srcnat"
      action             = "masquerade"
      out_interface_list = "WAN"
      order              = 100
    }
  }
}
