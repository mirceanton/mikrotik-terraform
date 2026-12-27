# =================================================================================================
# Firewall. Filter and NAT rules are evaluated by `order`; they are identified by name, so changing
# an `order` only moves the rule.
# =================================================================================================
locals {
  net   = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  hosts = local.net.hosts # every IP comes from network.hcl, by name
  vlan  = { for key, vlan in local.net.vlans : key => vlan.name }

  wan_interface       = read_terragrunt_config("${get_terragrunt_dir()}/wan.hcl").inputs.wan.name
  wireguard_interface = local.net.wireguard.interface
}

inputs = {
  firewall = {
    address_lists = {
      "no-internet" = {
        comment   = "Hosts that must not have internet access"
        addresses = [local.hosts.Management["comet-x"].ip, local.hosts.Untrusted.dehumidifier.ip]
      }
      "wireguard-trusted" = {
        comment   = "Personal WireGuard devices with trusted-level access"
        addresses = [local.hosts.wg1.mirkphone.ip, local.hosts.wg1.mirkbook.ip]
      }
      "exposed-services" = {
        comment = "Services exposed to other VLANs"
        addresses = [
          local.hosts.Services["kubernetes-gateway"].ip,
          local.hosts.Services.mqtt.ip,
          local.hosts.Services.minecraft.ip,
          local.hosts.Storage.nas.ip
        ]
      }
      "home-assistant-devices" = {
        comment   = "Untrusted-VLAN devices Home Assistant (home cluster) talks to directly"
        addresses = [local.hosts.Untrusted["bambu-printer"].ip, local.hosts.Untrusted["smart-tv"].ip]
      }
      "mikrotik-devices" = {
        comment   = "MikroTik switches/APs managed by Terragrunt CD (REST API)"
        addresses = [local.hosts.Management.hex.ip, local.hosts.Management["cap-ax"].ip, local.hosts.Management.crs310.ip]
      }
      "mikrotik-metrics-targets" = {
        comment   = "MikroTik switches/APs scraped by the utils cluster"
        addresses = [local.hosts.Management.hex.ip, local.hosts.Management["cap-ax"].ip]
      }
      "node-exporter-targets" = {
        comment   = "Hosts outside the cluster whose node-exporter (9100) the home cluster scrapes"
        addresses = [local.hosts.Untrusted["mirkdesk-pi"].ip, local.hosts.Untrusted["livingroom-pi"].ip]
      }
    }

    interface_lists = {
      WAN = {
        comment    = "All Public-Facing Interfaces"
        interfaces = [local.wan_interface]
      }
      LAN = {
        comment = "All Local Interfaces"
        interfaces = concat(
          ["bridge", local.wireguard_interface],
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
          local.wireguard_interface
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

    filter_rules = {
      # =========================================================================
      # GLOBAL RULES - Forward Chain
      # =========================================================================
      "fasttrack" = {
        chain            = "forward"
        action           = "fasttrack-connection"
        connection_state = "established,related"
        hw_offload       = true
        order            = 100
      }
      "accept-established-related-untracked-forward" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "established,related,untracked"
        order            = 110
      }
      "asymmetric-routing-fix-trusted-to-mgmt" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.vlan.Trusted
        out_interface    = local.vlan.Management
        order            = 120
      }
      "asymmetric-routing-fix-trusted-to-svc" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.vlan.Trusted
        out_interface    = local.vlan.Services
        order            = 121
      }
      "asymmetric-routing-fix-mgmt-to-svc" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.vlan.Management
        out_interface    = local.vlan.Services
        order            = 122
      }
      "asymmetric-routing-fix-wg-to-mgmt" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.wireguard_interface
        out_interface    = local.vlan.Management
        order            = 123
      }
      "drop-invalid-forward" = {
        chain            = "forward"
        action           = "drop"
        connection_state = "invalid"
        order            = 130
      }

      # =========================================================================
      # GLOBAL RULES - Input Chain
      # =========================================================================
      "accept-capsman-loopback" = {
        chain       = "input"
        action      = "accept"
        dst_address = "127.0.0.1"
        order       = 200
      }
      "allow-LAN-icmp" = {
        chain             = "input"
        action            = "accept"
        protocol          = "icmp"
        in_interface_list = "LAN"
        order             = 210
      }
      "allow-LAN-dhcp-67" = {
        chain             = "input"
        action            = "accept"
        protocol          = "udp"
        dst_port          = "67"
        in_interface_list = "LAN"
        order             = 211
      }
      "allow-LAN-dhcp-68" = {
        chain             = "input"
        action            = "accept"
        protocol          = "udp"
        dst_port          = "68"
        in_interface_list = "LAN"
        order             = 212
      }
      "allow-LAN-dns-tcp" = {
        chain             = "input"
        action            = "accept"
        protocol          = "tcp"
        dst_port          = "53"
        in_interface_list = "LAN"
        order             = 213
      }
      "allow-LAN-dns-udp" = {
        chain             = "input"
        action            = "accept"
        protocol          = "udp"
        dst_port          = "53"
        in_interface_list = "LAN"
        order             = 214
      }
      "allow-wireguard-input" = {
        chain    = "input"
        action   = "accept"
        protocol = "udp"
        dst_port = "13231"
        order    = 215
      }
      "accept-router-established-related-untracked" = {
        chain            = "input"
        action           = "accept"
        connection_state = "established,related,untracked"
        order            = 220
      }

      # =========================================================================
      # ZONE-BASED RULES
      # =========================================================================
      "allow-MANAGEMENT-input" = {
        chain        = "input"
        action       = "accept"
        in_interface = local.vlan.Management
        order        = 1100
      }
      "allow-MANAGEMENT-to-LAN" = {
        chain              = "forward"
        action             = "accept"
        in_interface       = local.vlan.Management
        out_interface_list = "LAN"
        order              = 1110
      }
      "allow-PN64-to-router-api" = {
        comment      = "external-dns (mikrotik webhook) on the home cluster"
        chain        = "input"
        action       = "accept"
        protocol     = "tcp"
        dst_port     = "443"
        in_interface = local.vlan.Services
        src_address  = local.hosts.Services.pn64.ip
        order        = 1120
      }

      "allow-zimaboard-to-router-api" = {
        comment      = "external-dns (mikrotik webhook) on the utils cluster"
        chain        = "input"
        action       = "accept"
        protocol     = "tcp"
        dst_port     = "443"
        in_interface = local.vlan.Utils
        src_address  = local.hosts.Utils.zimaboard.ip
        order        = 1121
      }

      "allow-zimaboard-to-router-metrics" = {
        comment      = "MikroTik exporter on utils -> router API-SSL"
        chain        = "input"
        action       = "accept"
        protocol     = "tcp"
        dst_port     = "8729"
        in_interface = local.vlan.Utils
        src_address  = local.hosts.Utils.zimaboard.ip
        order        = 1122
      }

      "allow-WG-TRUSTED-input" = {
        chain            = "input"
        action           = "accept"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
        order            = 1200
      }
      "allow-WG-TRUSTED-to-everything" = {
        chain            = "forward"
        action           = "accept"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
        order            = 1300
      }
      "allow-Trusted-through-WG" = {
        chain         = "forward"
        action        = "accept"
        in_interface  = local.vlan.Trusted
        out_interface = local.wireguard_interface
        order         = 1310
      }

      # Has to stay above allow-INTERNET_ONLY-to-internet, which covers the Management VLAN
      "drop-no-internet-to-internet" = {
        comment            = "KVMs must not have internet access"
        chain              = "forward"
        action             = "drop"
        src_address_list   = "no-internet"
        out_interface_list = "WAN"
        order              = 1399
      }
      "allow-INTERNET_ONLY-to-internet" = {
        chain              = "forward"
        action             = "accept"
        in_interface_list  = "INTERNET_ONLY"
        out_interface_list = "WAN"
        order              = 1400
      }
      "allow-CLIENTS-to-services" = {
        chain             = "forward"
        action            = "accept"
        in_interface_list = "CLIENTS"
        out_interface     = local.vlan.Services
        dst_address_list  = "exposed-services"
        order             = 1401
      }
      "allow-CLIENTS-to-nas" = {
        chain             = "forward"
        action            = "accept"
        in_interface_list = "CLIENTS"
        out_interface     = local.vlan.Storage
        dst_address_list  = "exposed-services"
        order             = 1402
      }
      "allow-NFS_CLIENTS-to-nas-nfs" = {
        chain             = "forward"
        action            = "accept"
        protocol          = "tcp"
        dst_port          = "2049"
        in_interface_list = "NFS_CLIENTS"
        out_interface     = local.vlan.Storage
        dst_address       = local.hosts.Storage.nas.ip
        order             = 1404
      }
      "allow-PN64-to-nas-https" = {
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Storage
        dst_address   = local.hosts.Storage.nas.ip
        order         = 1405
      }
      "allow-PN64-to-zigbee-coordinator" = {
        comment       = "zigbee2mqtt on the home cluster -> SLZB/Sonoff coordinator"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "6638"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Management
        dst_address   = local.hosts.Management["sonoff-dongle-max"].ip
        order         = 1406
      }
      "allow-PN64-to-zigbee-coordinator-icmp" = {
        comment       = "blackbox ping probe that gates zigbee2mqtt via KEDA"
        chain         = "forward"
        action        = "accept"
        protocol      = "icmp"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Management
        dst_address   = local.hosts.Management["sonoff-dongle-max"].ip
        order         = 1407
      }
      "allow-PN64-to-home-assistant-devices" = {
        comment          = "Home Assistant integrations (bambu_lab MQTT/FTPS/camera, androidtv_remote)"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        in_interface     = local.vlan.Services
        src_address      = local.hosts.Services.pn64.ip
        out_interface    = local.vlan.Untrusted
        dst_address_list = "home-assistant-devices"
        order            = 1408
      }
      # --- Monitoring from the home cluster (Prometheus / blackbox / ipmi-exporter) ---
      "allow-PN64-to-nas-metrics" = {
        comment       = "node-exporter 9100, cadvisor 8080, smartctl-exporter 9633 on the NAS"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "8080,9100,9633"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Storage
        dst_address   = local.hosts.Storage.nas.ip
        order         = 1409
      }
      "allow-PN64-to-gaming-pc-ssh" = {
        comment       = "Home Assistant Strata switch -> gaming PC SSH"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "22"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Untrusted
        dst_address   = local.hosts.Untrusted["gaming-pc"].ip
        order         = 1410
      }
      "allow-PN64-to-gaming-pc-strata" = {
        comment       = "Home cluster AgentGateway -> gaming PC Strata (8080), TEI (8081-8082), rerank proxy (8083), Speaches (8084)"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "8080-8084"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Untrusted
        dst_address   = local.hosts.Untrusted["gaming-pc"].ip
        order         = 1424
      }
      "allow-PN64-to-node-exporters" = {
        comment          = "node-exporter on hosts outside the cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "9100"
        in_interface     = local.vlan.Services
        src_address      = local.hosts.Services.pn64.ip
        dst_address_list = "node-exporter-targets"
        order            = 1411
      }
      "allow-PN64-to-mikrotik-api" = {
        comment          = "self-hosted GitHub runners (Terragrunt CD) -> MikroTik REST API"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address      = local.hosts.Services.pn64.ip
        out_interface    = local.vlan.Management
        dst_address_list = "mikrotik-devices"
        order            = 1413
      }
      "allow-PN64-to-nas-api" = {
        comment       = "self-hosted GitHub runners (truenas-terraform) -> TrueNAS WebSocket API on nas.mgmt"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Management
        dst_address   = local.hosts.Management.nas.ip
        order         = 1414
      }
      "allow-zimaboard-to-mikrotik-api" = {
        comment          = "GitHub runners on the utils cluster (Terragrunt CD) -> MikroTik REST API"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Utils
        src_address      = local.hosts.Utils.zimaboard.ip
        out_interface    = local.vlan.Management
        dst_address_list = "mikrotik-devices"
        order            = 1415
      }
      "allow-zimaboard-to-nas-api" = {
        comment       = "GitHub runners on the utils cluster (truenas-terraform) -> TrueNAS WebSocket API"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Utils
        src_address   = local.hosts.Utils.zimaboard.ip
        out_interface = local.vlan.Management
        dst_address   = local.hosts.Management.nas.ip
        order         = 1416
      }
      "allow-zimaboard-to-nas-metrics" = {
        comment       = "Prometheus on utils -> TrueNAS exporters"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "8080,9100,9633"
        in_interface  = local.vlan.Utils
        src_address   = local.hosts.Utils.zimaboard.ip
        out_interface = local.vlan.Storage
        dst_address   = local.hosts.Storage.nas.ip
        order         = 1419
      }
      "allow-zimaboard-to-nas-bmc-ipmi" = {
        comment       = "admin ipmi-exporter -> NAS BMC (RMCP+)"
        chain         = "forward"
        action        = "accept"
        protocol      = "udp"
        dst_port      = "623"
        in_interface  = local.vlan.Utils
        src_address   = local.hosts.Utils.zimaboard.ip
        out_interface = local.vlan.Management
        dst_address   = local.hosts.Management["bmc-nas"].ip
        order         = 1421
      }
      "allow-zimaboard-to-livingroom-pi-metrics" = {
        comment       = "admin Prometheus -> living room Pi node-exporter"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "9100"
        in_interface  = local.vlan.Utils
        src_address   = local.hosts.Utils.zimaboard.ip
        out_interface = local.vlan.Untrusted
        dst_address   = local.hosts.Untrusted["livingroom-pi"].ip
        order         = 1422
      }
      "allow-zimaboard-to-mikrotik-metrics" = {
        comment          = "MikroTik exporter on utils -> switches and AP API-SSL"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "8729"
        in_interface     = local.vlan.Utils
        src_address      = local.hosts.Utils.zimaboard.ip
        out_interface    = local.vlan.Management
        dst_address_list = "mikrotik-metrics-targets"
        order            = 1420
      }
      "allow-PN64-to-utils-connect" = {
        comment       = "external-secrets on the home cluster -> 1Password Connect on the utils cluster"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Utils
        dst_address   = local.hosts.Utils["onepassword-connect"].ip
        order         = 1417
      }
      "allow-PN64-to-utils-keycloak" = {
        comment       = "Home Envoy -> dedicated Keycloak gateway on the utils cluster"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Utils
        dst_address   = local.hosts.Utils["keycloak-gateway"].ip
        order         = 1423
      }
      "allow-PN64-to-utils-registry" = {
        comment       = "Home cluster node -> dedicated registry gateway on the utils cluster"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "443"
        in_interface  = local.vlan.Services
        src_address   = local.hosts.Services.pn64.ip
        out_interface = local.vlan.Utils
        dst_address   = local.hosts.Utils["registry-gateway"].ip
        order         = 1418
      }
      "allow-NAS-to-utils-syslog" = {
        comment       = "TrueNAS -> syslog (victoria-logs) on the utils cluster"
        chain         = "forward"
        action        = "accept"
        protocol      = "tcp"
        dst_port      = "514"
        in_interface  = local.vlan.Storage
        src_address   = local.hosts.Storage.nas.ip
        out_interface = local.vlan.Utils
        dst_address   = local.hosts.Utils["victoria-logs"].ip
        order         = 1425
      }
      "allow-PN64-icmp-to-LAN" = {
        comment            = "blackbox ping probes from the home cluster"
        chain              = "forward"
        action             = "accept"
        protocol           = "icmp"
        in_interface       = local.vlan.Services
        src_address        = local.hosts.Services.pn64.ip
        out_interface_list = "LAN"
        order              = 1412
      }
      "allow-NAS-to-internet" = {
        chain              = "forward"
        action             = "accept"
        in_interface       = local.vlan.Storage
        src_address        = local.hosts.Storage.nas.ip
        out_interface_list = "WAN"
        order              = 1403
      }

      # ========================================================================
      # DEFAULT DENY
      # =========================================================================
      "drop-all-forward" = {
        chain        = "forward"
        action       = "drop"
        in_interface = "!${local.vlan.Trusted}"
        order        = 9000
      }
      "drop-all-input" = {
        chain        = "input"
        action       = "drop"
        in_interface = "!${local.vlan.Trusted}"
        order        = 9010
      }
    }
  }
}
