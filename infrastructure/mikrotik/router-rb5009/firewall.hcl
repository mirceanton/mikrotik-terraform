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

  # One address list per tag used in network.hcl. A tag missing here fails the unit, so every list
  # gets a description.
  address_list_comments = {
    "home-cluster"             = "Home (HomeOps) cluster nodes"
    "utils-cluster"            = "Utils cluster nodes"
    "no-internet"              = "Hosts that must not have internet access"
    "wireguard-trusted"        = "Personal WireGuard devices with trusted-level access"
    "exposed-services"         = "Services exposed to other VLANs"
    "home-assistant-devices"   = "Untrusted-VLAN devices Home Assistant (home cluster) talks to directly"
    "mikrotik-devices"         = "MikroTik switches/APs managed by Terragrunt CD (REST API)"
    "mikrotik-metrics-targets" = "MikroTik switches/APs scraped by the utils cluster"
  }
}

inputs = {
  firewall = {
    address_lists = merge(
      {
        for tag, addresses in local.net.tagged :
        tag => { comment = local.address_list_comments[tag], addresses = addresses }
      },
      {
        "cloudflare" = {
          comment   = "Cloudflare proxy IPv4 ranges, the only sources allowed to reach the DMZ gateway"
          addresses = local.net.external.cloudflare_proxy_ipv4
        }
      },
    )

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
          local.vlan.Utils
          # DMZ is deliberately absent: it gets a narrower set of ports (allow-DMZ-to-internet-*)
        ]
      }
      # Internet-facing and guest zones. They get DHCP + ICMP from the router and the internet,
      # nothing else: no router DNS (their DHCP hands out public resolvers), no internal VLANs.
      ISOLATED = {
        comment = "Zones that must never reach the router or internal networks"
        interfaces = [
          local.vlan.DMZ,
          local.vlan.Guest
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
      # HTTPS only: set Cloudflare to "Always Use HTTPS" + SSL "Full (strict)" so it never talks to
      # the origin on port 80. Anything not coming from Cloudflare is not forwarded and falls
      # through to the input chain, where it is dropped.
      "dstnat-cloudflare-to-dmz-gateway" = {
        comment           = "Cloudflare-proxied HTTPS -> envoy-external on the public cluster"
        chain             = "dstnat"
        action            = "dst-nat"
        protocol          = "tcp"
        dst_port          = "443"
        in_interface_list = "WAN"
        src_address_list  = "cloudflare"
        to_addresses      = local.hosts.DMZ["envoy-external"].ip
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
      # NAS web UI/SSH live on its Management IP but it routes via Storage; drop once the NAS UI
      # moves onto the bond.
      "asymmetric-routing-fix-wg-to-mgmt" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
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
      # Management address. Who may reach that address is decided by the rules below (Trusted,
      # WG-trusted, Management, and the home-cluster/utils-cluster exceptions).
      "drop-admin-services-off-mgmt-ip" = {
        comment     = "Router admin services only on the Management IP"
        chain       = "input"
        action      = "drop"
        protocol    = "tcp"
        dst_port    = "22,80,443,8291,8728,8729"
        dst_address = "!${local.net.router.Management}"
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
      # Explicit guard so that no allow rule added below can ever open a path from the DMZ (public
      # cluster) or Guest into an internal VLAN. Replies to connections initiated from inside are
      # already accepted by the established/related rule above.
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
        in_interface = local.vlan.Management
        order        = 1100
      }
      "allow-home-cluster-to-router-api" = {
        comment          = "external-dns (mikrotik webhook) on the home cluster"
        chain            = "input"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        order            = 1120
      }

      "allow-utils-cluster-to-router-api" = {
        comment          = "external-dns (mikrotik webhook) on the utils cluster"
        chain            = "input"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        order            = 1121
      }

      "allow-utils-cluster-to-router-metrics" = {
        comment          = "MikroTik exporter on utils -> router API-SSL"
        chain            = "input"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "8729"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        order            = 1122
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
      # The public cluster only needs web, DNS and NTP outbound (Flux over HTTPS, OCI/image pulls,
      # ACME DNS-01 + external-dns via the Cloudflare API, Talos NTP).
      "allow-DMZ-to-internet-tcp" = {
        chain              = "forward"
        action             = "accept"
        protocol           = "tcp"
        dst_port           = "53,80,443"
        in_interface       = local.vlan.DMZ
        out_interface_list = "WAN"
        order              = 1430
      }
      "allow-DMZ-to-internet-udp" = {
        chain              = "forward"
        action             = "accept"
        protocol           = "udp"
        dst_port           = "53,123"
        in_interface       = local.vlan.DMZ
        out_interface_list = "WAN"
        order              = 1431
      }
      "allow-DMZ-to-internet-icmp" = {
        chain              = "forward"
        action             = "accept"
        protocol           = "icmp"
        in_interface       = local.vlan.DMZ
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
        out_interface     = local.vlan.DMZ
        dst_address       = local.hosts.DMZ["envoy-external"].ip
        order             = 1440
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
      "allow-home-cluster-to-nas-https" = {
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Storage
        dst_address      = local.hosts.Storage.nas.ip
        order            = 1405
      }
      "allow-home-cluster-to-zigbee-coordinator" = {
        comment          = "zigbee2mqtt on the home cluster -> SLZB/Sonoff coordinator"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "6638"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Management
        dst_address      = local.hosts.Management["sonoff-dongle-max"].ip
        order            = 1406
      }
      "allow-home-cluster-to-zigbee-coordinator-icmp" = {
        comment          = "blackbox ping probe that gates zigbee2mqtt via KEDA"
        chain            = "forward"
        action           = "accept"
        protocol         = "icmp"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Management
        dst_address      = local.hosts.Management["sonoff-dongle-max"].ip
        order            = 1407
      }
      "allow-home-cluster-to-home-assistant-devices" = {
        comment          = "Home Assistant integrations (bambu_lab MQTT/FTPS/camera, androidtv_remote)"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Untrusted
        dst_address_list = "home-assistant-devices"
        order            = 1408
      }
      "allow-home-cluster-to-gaming-pc-ssh" = {
        comment          = "Home Assistant Strata switch -> gaming PC SSH"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "22"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Untrusted
        dst_address      = local.hosts.Untrusted["gaming-pc"].ip
        order            = 1410
      }
      "allow-home-cluster-to-gaming-pc-strata" = {
        comment          = "Home cluster AgentGateway -> gaming PC Strata (8080), TEI (8081-8082), rerank proxy (8083), Speaches (8084)"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "8080-8084"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Untrusted
        dst_address      = local.hosts.Untrusted["gaming-pc"].ip
        order            = 1424
      }
      "allow-home-cluster-to-nas-api" = {
        comment          = "self-hosted GitHub runners (truenas-terraform) -> TrueNAS WebSocket API on nas.mgmt"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Management
        dst_address      = local.hosts.Management.nas.ip
        order            = 1414
      }
      "allow-utils-cluster-to-mikrotik-api" = {
        comment          = "GitHub runners on the utils cluster (Terragrunt CD) -> MikroTik REST API"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Management
        dst_address_list = "mikrotik-devices"
        order            = 1415
      }
      "allow-utils-cluster-to-nas-api" = {
        comment          = "GitHub runners on the utils cluster (truenas-terraform) -> TrueNAS WebSocket API"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Management
        dst_address      = local.hosts.Management.nas.ip
        order            = 1416
      }
      "allow-utils-cluster-to-nas-metrics" = {
        comment          = "Prometheus on utils -> TrueNAS exporters"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "8080,9100,9633"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Storage
        dst_address      = local.hosts.Storage.nas.ip
        order            = 1419
      }
      "allow-utils-cluster-to-nas-bmc-ipmi" = {
        comment          = "admin ipmi-exporter -> NAS BMC (RMCP+)"
        chain            = "forward"
        action           = "accept"
        protocol         = "udp"
        dst_port         = "623"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Management
        dst_address      = local.hosts.Management["bmc-nas"].ip
        order            = 1421
      }
      "allow-utils-cluster-to-livingroom-pi-metrics" = {
        comment          = "admin Prometheus -> living room Pi node-exporter"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "9100"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Untrusted
        dst_address      = local.hosts.Untrusted["livingroom-pi"].ip
        order            = 1422
      }
      "allow-utils-cluster-to-mikrotik-metrics" = {
        comment          = "MikroTik exporter on utils -> switches and AP API-SSL"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "8729"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Management
        dst_address_list = "mikrotik-metrics-targets"
        order            = 1420
      }
      "allow-home-cluster-to-utils-connect" = {
        comment          = "external-secrets on the home cluster -> 1Password Connect on the utils cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Utils
        dst_address      = local.hosts.Utils["onepassword-connect"].ip
        order            = 1417
      }
      "allow-home-cluster-to-utils-keycloak" = {
        comment          = "Home Envoy -> dedicated Keycloak gateway on the utils cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Utils
        dst_address      = local.hosts.Utils["keycloak-gateway"].ip
        order            = 1423
      }
      "allow-home-cluster-to-utils-registry" = {
        comment          = "Home cluster node -> dedicated registry gateway on the utils cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Utils
        dst_address      = local.hosts.Utils["registry-gateway"].ip
        order            = 1418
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
      "allow-utils-cluster-to-nas-iscsi" = {
        comment          = "Garage volumes of the utils cluster, over iSCSI"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "3260"
        in_interface     = local.vlan.Utils
        src_address_list = "utils-cluster"
        out_interface    = local.vlan.Storage
        dst_address      = local.hosts.Storage.nas.ip
        order            = 1426
      }
      "allow-home-cluster-to-utils-garage" = {
        comment          = "Home cluster backups -> dedicated Garage gateway on the utils cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "tcp"
        dst_port         = "443"
        in_interface     = local.vlan.Services
        src_address_list = "home-cluster"
        out_interface    = local.vlan.Utils
        dst_address      = local.hosts.Utils["garage-gateway"].ip
        order            = 1427
      }
      "allow-mikrotik-devices-to-utils-syslog" = {
        comment          = "Switches and AP -> syslog (victoria-logs) on the utils cluster"
        chain            = "forward"
        action           = "accept"
        protocol         = "udp"
        dst_port         = "514"
        in_interface     = local.vlan.Management
        src_address_list = "mikrotik-devices"
        out_interface    = local.vlan.Utils
        dst_address      = local.hosts.Utils["victoria-logs"].ip
        order            = 1428
      }
      "allow-home-cluster-icmp-to-LAN" = {
        comment            = "blackbox ping probes from the home cluster"
        chain              = "forward"
        action             = "accept"
        protocol           = "icmp"
        in_interface       = local.vlan.Services
        src_address_list   = "home-cluster"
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
