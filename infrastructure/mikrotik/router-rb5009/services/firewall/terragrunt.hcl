include "root" { path = find_in_parent_folders("root.hcl") }
include "provider" { path = find_in_parent_folders("provider.hcl") }

dependencies {
  paths = [find_in_parent_folders("mikrotik/router-rb5009")]
}

locals {
  mikrotik_globals = read_terragrunt_config(find_in_parent_folders("globals.hcl")).locals

  wireguard_interface = "wg1"
  pppoe_interface     = "PPPoE-Digi"

  mirkphone_ip     = "172.16.69.11"
  mirkbook_ip      = "172.16.69.14"
  kubernetes_gw_ip = "10.0.10.250"
  mqtt_svc_ip      = "10.0.10.252"
  minecraft_svc_ip = "10.0.10.253"
  nas_ip           = "10.255.255.245"
  dmz_gateway_ip   = "172.16.30.15" # envoy-external on the public cluster (public-ops)
  router_mgmt_ip   = "10.0.0.1"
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

terraform {
  source = "git::https://github.com/mirceanton/terraform-modules-routeros.git//modules/firewall?ref=v0.4.0"
}

inputs = {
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
    # Source: https://www.cloudflare.com/ips-v4 (fetched 2026-12-20). Cloudflare changes these
    # rarely, but a new range missing here means visitors routed through it get dropped.
    "cloudflare" = {
      comment = "Cloudflare proxy IPv4 ranges, the only sources allowed to reach the DMZ gateway"
      addresses = [
        "173.245.48.0/20",
        "103.21.244.0/22",
        "103.22.200.0/22",
        "103.31.4.0/22",
        "141.101.64.0/18",
        "108.162.192.0/18",
        "190.93.240.0/20",
        "188.114.96.0/20",
        "197.234.240.0/22",
        "198.41.128.0/17",
        "162.158.0.0/15",
        "104.16.0.0/13",
        "104.24.0.0/14",
        "172.64.0.0/13",
        "131.0.72.0/22",
      ]
    }
  }

  interface_lists = {
    WAN = {
      comment    = "All Public-Facing Interfaces"
      interfaces = [local.pppoe_interface]
    }
    LAN = {
      comment = "All Local Interfaces"
      interfaces = concat(
        ["bridge", local.wireguard_interface],
        [for v in local.mikrotik_globals.vlans : v.name]
      )
    }

    INTERNET_ONLY = {
      comment = "VLANs with internet-only access"
      interfaces = [
        local.mikrotik_globals.vlans.Guest.name,
        local.mikrotik_globals.vlans.Untrusted.name,
        local.mikrotik_globals.vlans.Management.name,
        local.mikrotik_globals.vlans.Services.name,
        local.mikrotik_globals.vlans.Utils.name,
        # DMZ is deliberately absent: it gets a narrower set of ports (allow-DMZ-to-internet-*)
      ]
    }
    # Internet-facing and guest zones. They get DHCP + ICMP from the router and the internet,
    # nothing else: no router DNS (their DHCP hands out public resolvers), no internal VLANs.
    ISOLATED = {
      comment = "Zones that must never reach the router or internal networks"
      interfaces = [
        local.mikrotik_globals.vlans.DMZ.name,
        local.mikrotik_globals.vlans.Guest.name
      ]
    }
    NFS_CLIENTS = {
      comment = "VLANs allowed NFS access to the NAS"
      interfaces = [
        local.mikrotik_globals.vlans.Services.name,
        local.mikrotik_globals.vlans.Utils.name
      ]
    }
    CLIENTS = {
      comment = "VLANs allowed limited access to exposed services"
      interfaces = [local.mikrotik_globals.vlans.Untrusted.name,
        local.mikrotik_globals.vlans.Management.name,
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
    # HTTPS only: set Cloudflare to "Always Use HTTPS" + SSL "Full (strict)" so it never
    # talks to the origin on port 80. Anything not coming from Cloudflare is not forwarded
    # and falls through to the input chain, where it is dropped.
    "dstnat-cloudflare-to-dmz-gateway" = {
      comment           = "Cloudflare-proxied HTTPS -> envoy-external on the public cluster"
      chain             = "dstnat"
      action            = "dst-nat"
      protocol          = "tcp"
      dst_port          = "443"
      in_interface_list = "WAN"
      src_address_list  = "cloudflare"
      to_addresses      = local.dmz_gateway_ip
      order             = 200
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
    # NAS web UI/SSH live on its Management IP but it routes via Storage; drop once the NAS
    # UI moves onto the bond (see TrueNAS plan).
    "asymmetric-routing-fix-wg-to-mgmt" = {
      chain            = "forward"
      action           = "accept"
      connection_state = "invalid"
      in_interface     = local.wireguard_interface
      src_address_list = "wireguard-trusted"
      out_interface    = local.mikrotik_globals.vlans.Management.name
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
      chain        = "input"
      action       = "accept"
      in_interface = "lo"
      dst_address  = "127.0.0.1"
      order        = 200
    }

    # ISOLATED zones get DHCP + ICMP from the router and nothing else. Must stay above the
    # allow-LAN-* rules, since LAN also contains these VLANs.
    "allow-ISOLATED-dhcp" = {
      chain             = "input"
      action            = "accept"
      protocol          = "udp"
      dst_port          = "67"
      in_interface_list = "ISOLATED"
      order             = 201
    }
    "allow-ISOLATED-icmp" = {
      chain             = "input"
      action            = "accept"
      protocol          = "icmp"
      in_interface_list = "ISOLATED"
      order             = 202
    }
    "drop-ISOLATED-input" = {
      chain             = "input"
      action            = "drop"
      in_interface_list = "ISOLATED"
      order             = 203
    }

    # Router admin services (SSH, REST/www-ssl, Winbox, API, API-SSL) answer only on the
    # Management address. Everything that manages or scrapes the router targets 10.0.0.1;
    # who may reach that address is decided by the rules below (Trusted, WG-trusted,
    # Management, and the PN64/Zimaboard exceptions).
    "drop-admin-services-off-mgmt-ip" = {
      comment     = "Router admin services only on the Management IP"
      chain       = "input"
      action      = "drop"
      protocol    = "tcp"
      dst_port    = "22,80,443,8291,8728,8729"
      dst_address = "!${local.router_mgmt_ip}"
      order       = 204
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
    # Explicit guard so that no allow rule added below can ever open a path from the DMZ
    # (public cluster) or Guest into an internal VLAN. Replies to connections initiated
    # from inside are already accepted by the established/related rule above.
    "drop-ISOLATED-to-internal" = {
      comment            = "DMZ/Guest may only reach the internet"
      chain              = "forward"
      action             = "drop"
      in_interface_list  = "ISOLATED"
      out_interface_list = "!WAN"
      order              = 1050
    }

    "allow-MANAGEMENT-input" = {
      chain        = "input"
      action       = "accept"
      in_interface = local.mikrotik_globals.vlans.Management.name
      order        = 1100
    }
    "allow-PN64-to-router-api" = {
      comment      = "external-dns (mikrotik webhook) on the home cluster"
      chain        = "input"
      action       = "accept"
      protocol     = "tcp"
      dst_port     = "443"
      in_interface = local.mikrotik_globals.vlans.Services.name
      src_address  = local.pn64_ip
      order        = 1120
    }

    "allow-zimaboard-to-router-api" = {
      comment      = "external-dns (mikrotik webhook) on the utils cluster"
      chain        = "input"
      action       = "accept"
      protocol     = "tcp"
      dst_port     = "443"
      in_interface = local.mikrotik_globals.vlans.Utils.name
      src_address  = local.zimaboard_ip
      order        = 1121
    }

    "allow-zimaboard-to-router-metrics" = {
      comment      = "MikroTik exporter on utils -> router API-SSL"
      chain        = "input"
      action       = "accept"
      protocol     = "tcp"
      dst_port     = "8729"
      in_interface = local.mikrotik_globals.vlans.Utils.name
      src_address  = local.zimaboard_ip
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
    # The public cluster only needs web, DNS and NTP outbound (Flux over HTTPS, OCI/image
    # pulls, ACME DNS-01 + external-dns via the Cloudflare API, Talos NTP).
    "allow-DMZ-to-internet-tcp" = {
      chain              = "forward"
      action             = "accept"
      protocol           = "tcp"
      dst_port           = "53,80,443"
      in_interface       = local.mikrotik_globals.vlans.DMZ.name
      out_interface_list = "WAN"
      order              = 1430
    }
    "allow-DMZ-to-internet-udp" = {
      chain              = "forward"
      action             = "accept"
      protocol           = "udp"
      dst_port           = "53,123"
      in_interface       = local.mikrotik_globals.vlans.DMZ.name
      out_interface_list = "WAN"
      order              = 1431
    }
    "allow-DMZ-to-internet-icmp" = {
      chain              = "forward"
      action             = "accept"
      protocol           = "icmp"
      in_interface       = local.mikrotik_globals.vlans.DMZ.name
      out_interface_list = "WAN"
      order              = 1432
    }
    "allow-cloudflare-to-dmz-gateway" = {
      comment           = "Port-forwarded HTTPS from Cloudflare -> envoy-external (see dstnat rule)"
      chain             = "forward"
      action            = "accept"
      protocol          = "tcp"
      dst_port          = "443"
      in_interface_list = "WAN"
      src_address_list  = "cloudflare"
      out_interface     = local.mikrotik_globals.vlans.DMZ.name
      dst_address       = local.dmz_gateway_ip
      order             = 1440
    }
    "allow-CLIENTS-to-services" = {
      chain             = "forward"
      action            = "accept"
      in_interface_list = "CLIENTS"
      out_interface     = local.mikrotik_globals.vlans.Services.name
      dst_address_list  = "exposed-services"
      order             = 1401
    }
    "allow-CLIENTS-to-nas" = {
      chain             = "forward"
      action            = "accept"
      in_interface_list = "CLIENTS"
      out_interface     = local.mikrotik_globals.vlans.Storage.name
      dst_address_list  = "exposed-services"
      order             = 1402
    }
    "allow-NFS_CLIENTS-to-nas-nfs" = {
      chain             = "forward"
      action            = "accept"
      protocol          = "tcp"
      dst_port          = "2049"
      in_interface_list = "NFS_CLIENTS"
      out_interface     = local.mikrotik_globals.vlans.Storage.name
      dst_address       = local.nas_ip
      order             = 1404
    }
    "allow-PN64-to-nas-https" = {
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Storage.name
      dst_address   = local.nas_ip
      order         = 1405
    }
    "allow-PN64-to-zigbee-coordinator" = {
      comment       = "zigbee2mqtt on the home cluster -> SLZB/Sonoff coordinator"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "6638"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Management.name
      dst_address   = local.zigbee_coordinator_ip
      order         = 1406
    }
    "allow-PN64-to-zigbee-coordinator-icmp" = {
      comment       = "blackbox ping probe that gates zigbee2mqtt via KEDA"
      chain         = "forward"
      action        = "accept"
      protocol      = "icmp"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Management.name
      dst_address   = local.zigbee_coordinator_ip
      order         = 1407
    }
    "allow-PN64-to-home-assistant-devices" = {
      comment          = "Home Assistant integrations (bambu_lab MQTT/FTPS/camera, androidtv_remote)"
      chain            = "forward"
      action           = "accept"
      protocol         = "tcp"
      in_interface     = local.mikrotik_globals.vlans.Services.name
      src_address      = local.pn64_ip
      out_interface    = local.mikrotik_globals.vlans.Untrusted.name
      dst_address_list = "home-assistant-devices"
      order            = 1408
    }
    "allow-PN64-to-gaming-pc-ssh" = {
      comment       = "Home Assistant Strata switch -> gaming PC SSH"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "22"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Untrusted.name
      dst_address   = local.gaming_pc_ip
      order         = 1410
    }
    "allow-PN64-to-gaming-pc-strata" = {
      comment       = "Home cluster AgentGateway -> gaming PC Strata (8080), TEI (8081-8082), rerank proxy (8083), Speaches (8084)"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "8080-8084"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Untrusted.name
      dst_address   = local.gaming_pc_ip
      order         = 1424
    }
    "allow-PN64-to-nas-api" = {
      comment       = "self-hosted GitHub runners (truenas-terraform) -> TrueNAS WebSocket API on nas.mgmt"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Management.name
      dst_address   = local.nas_mgmt_ip
      order         = 1414
    }
    "allow-zimaboard-to-mikrotik-api" = {
      comment          = "GitHub runners on the utils cluster (Terragrunt CD) -> MikroTik REST API"
      chain            = "forward"
      action           = "accept"
      protocol         = "tcp"
      dst_port         = "443"
      in_interface     = local.mikrotik_globals.vlans.Utils.name
      src_address      = local.zimaboard_ip
      out_interface    = local.mikrotik_globals.vlans.Management.name
      dst_address_list = "mikrotik-devices"
      order            = 1415
    }
    "allow-zimaboard-to-nas-api" = {
      comment       = "GitHub runners on the utils cluster (truenas-terraform) -> TrueNAS WebSocket API"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Utils.name
      src_address   = local.zimaboard_ip
      out_interface = local.mikrotik_globals.vlans.Management.name
      dst_address   = local.nas_mgmt_ip
      order         = 1416
    }
    "allow-zimaboard-to-nas-metrics" = {
      comment       = "Prometheus on utils -> TrueNAS exporters"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "8080,9100,9633"
      in_interface  = local.mikrotik_globals.vlans.Utils.name
      src_address   = local.zimaboard_ip
      out_interface = local.mikrotik_globals.vlans.Storage.name
      dst_address   = local.nas_ip
      order         = 1419
    }
    "allow-zimaboard-to-nas-bmc-ipmi" = {
      comment       = "admin ipmi-exporter -> NAS BMC (RMCP+)"
      chain         = "forward"
      action        = "accept"
      protocol      = "udp"
      dst_port      = "623"
      in_interface  = local.mikrotik_globals.vlans.Utils.name
      src_address   = local.zimaboard_ip
      out_interface = local.mikrotik_globals.vlans.Management.name
      dst_address   = local.nas_bmc_ip
      order         = 1421
    }
    "allow-zimaboard-to-livingroom-pi-metrics" = {
      comment       = "admin Prometheus -> living room Pi node-exporter"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "9100"
      in_interface  = local.mikrotik_globals.vlans.Utils.name
      src_address   = local.zimaboard_ip
      out_interface = local.mikrotik_globals.vlans.Untrusted.name
      dst_address   = "192.168.42.70"
      order         = 1422
    }
    "allow-zimaboard-to-mikrotik-metrics" = {
      comment          = "MikroTik exporter on utils -> switches and AP API-SSL"
      chain            = "forward"
      action           = "accept"
      protocol         = "tcp"
      dst_port         = "8729"
      in_interface     = local.mikrotik_globals.vlans.Utils.name
      src_address      = local.zimaboard_ip
      out_interface    = local.mikrotik_globals.vlans.Management.name
      dst_address_list = "mikrotik-metrics-targets"
      order            = 1420
    }
    "allow-PN64-to-utils-connect" = {
      comment       = "external-secrets on the home cluster -> 1Password Connect on the utils cluster"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Utils.name
      dst_address   = "10.0.20.18"
      order         = 1417
    }
    "allow-PN64-to-utils-keycloak" = {
      comment       = "Home Envoy -> dedicated Keycloak gateway on the utils cluster"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Utils.name
      dst_address   = "10.0.20.20"
      order         = 1423
    }
    "allow-PN64-to-utils-registry" = {
      comment       = "Home cluster node -> dedicated registry gateway on the utils cluster"
      chain         = "forward"
      action        = "accept"
      protocol      = "tcp"
      dst_port      = "443"
      in_interface  = local.mikrotik_globals.vlans.Services.name
      src_address   = local.pn64_ip
      out_interface = local.mikrotik_globals.vlans.Utils.name
      dst_address   = "10.0.20.19"
      order         = 1418
    }
    "allow-PN64-icmp-to-LAN" = {
      comment            = "blackbox ping probes from the home cluster"
      chain              = "forward"
      action             = "accept"
      protocol           = "icmp"
      in_interface       = local.mikrotik_globals.vlans.Services.name
      src_address        = local.pn64_ip
      out_interface_list = "LAN"
      order              = 1412
    }
    "allow-NAS-to-internet" = {
      chain              = "forward"
      action             = "accept"
      in_interface       = local.mikrotik_globals.vlans.Storage.name
      src_address        = local.nas_ip
      out_interface_list = "WAN"
      order              = 1403
    }

    # ========================================================================
    # DEFAULT DENY
    # =========================================================================
    "drop-all-forward" = {
      chain        = "forward"
      action       = "drop"
      in_interface = "!${local.mikrotik_globals.vlans.Trusted.name}"
      order        = 9000
    }
    "drop-all-input" = {
      chain        = "input"
      action       = "drop"
      in_interface = "!${local.mikrotik_globals.vlans.Trusted.name}"
      order        = 9010
    }
  }
}
