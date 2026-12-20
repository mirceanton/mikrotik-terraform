# =================================================================================================
# Network inventory: the ONLY place IP addresses, subnets and MACs are written down.
#
# Everything else (DHCP leases, firewall address lists and rules, router users, providers,
# WireGuard peers, static routes, DNS) reads it from here by name. Moving a host or renumbering
# a VLAN is a change to this file alone.
#
#   vlans     - one entry per VLAN: ID, subnet, DHCP settings. The router is .1 on each.
#   wireguard - the VPN interface and its subnet.
#   hosts     - grouped by the router interface they sit behind (VLAN name or the WireGuard
#               interface). Keys are the host names (DHCP lease names / WireGuard peer names),
#               so a multi-homed host (e.g. the NAS) appears once per network it is on.
#                 ip     - required
#                 mac    - creates a static DHCP lease; omit for VIPs / LoadBalancer IPs
#                 tags   - each tag is a firewall address list holding every host carrying it
#                          (its comment lives in the firewall unit, which fails on an unknown tag)
#                 comment, routes - WireGuard peers only (routes = remote LANs behind the peer)
#   external  - addresses that aren't ours (public resolvers, Cloudflare's proxy ranges).
#
# Reference hosts with index syntax, as most names contain dashes:
#   local.net.hosts.Management["sonoff-dongle-max"].ip
# =================================================================================================
locals {
  vlans = {
    Trusted = {
      name      = "Trusted", vlan_id = 1969, cidr = "192.168.69.0/24", domain = "trst.h.mirceanton.com"
      dhcp_pool = [190, 199]
    }
    Untrusted = {
      name      = "Untrusted", vlan_id = 1942, cidr = "192.168.42.0/24", domain = "utrst.h.mirceanton.com"
      dhcp_pool = [100, 199]
    }

    # Public cluster. Isolated: DHCP hands out public resolvers instead of the router.
    DMZ = {
      name      = "DMZ", vlan_id = 1730, cidr = "172.16.30.0/24", domain = "dmz.h.mirceanton.com"
      dhcp_pool = [195, 199], dns = "public"
    }
    Guest = {
      name      = "Guest", vlan_id = 1742, cidr = "172.16.42.0/24", domain = "gst.h.mirceanton.com"
      dhcp_pool = [10, 250], dns = "public"
    }

    Management = {
      name      = "Management", vlan_id = 1000, cidr = "10.0.0.0/24", domain = "mgmt.h.mirceanton.com"
      dhcp_pool = [195, 199]
    }
    # HomeOps cluster
    Services = {
      name      = "Services", vlan_id = 1010, cidr = "10.0.10.0/24", domain = "svc.h.mirceanton.com"
      dhcp_pool = [195, 199]
    }
    # Utils cluster
    Utils = {
      name      = "Utils", vlan_id = 1020, cidr = "10.0.20.0/24", domain = "utils.h.mirceanton.com"
      dhcp_pool = [195, 199]
    }
    # NAS only. Not routed: DHCP clients get no default gateway.
    Storage = {
      name      = "Storage", vlan_id = 1255, cidr = "10.255.255.0/24", domain = "stor.h.mirceanton.com"
      dhcp_pool = [195, 199], routed = false
    }
  }

  wireguard = { interface = "wg1", cidr = "172.16.69.0/24" }

  hosts = {
    Management = {
      # Network infrastructure
      hex    = { ip = "10.0.0.4", mac = "F4:1E:57:31:05:41", tags = ["mikrotik-devices", "mikrotik-metrics-targets"] }
      cap-ax = { ip = "10.0.0.5", mac = "D4:01:C3:01:26:EB", tags = ["mikrotik-devices", "mikrotik-metrics-targets"] }
      crs310 = { ip = "10.0.0.6", mac = "38:32:7A:57:63:EC", tags = ["mikrotik-devices"] }

      # BMCs and KVMs
      comet-x = { ip = "10.0.0.8", mac = "94:83:C4:F4:74:EC", tags = ["no-internet"] }
      bmc-nas = { ip = "10.0.0.10", mac = "3C:EC:EF:39:1B:70" }

      home-ops = { ip = "10.0.0.15", mac = "74:56:3c:9e:bf:1a" }

      # Proxmox cluster
      pve02 = { ip = "10.0.0.22", mac = "74:56:3c:99:5b:ce" }
      pve03 = { ip = "10.0.0.23", mac = "74:56:3c:b2:e5:a8" }

      # Other devices
      sonoff-dongle-max = { ip = "10.0.0.99", mac = "94:54:C5:27:FC:DB" }
      nas               = { ip = "10.0.0.245", mac = "3C:EC:EF:20:BE:42" }
    }

    Services = {
      pn64     = { ip = "10.0.10.10", mac = "08:BF:B8:69:9D:C8", tags = ["home-cluster"] }
      home-ops = { ip = "10.0.10.15", mac = "F4:52:14:87:14:90" }

      # LoadBalancer IPs on the home cluster
      kubernetes-gateway = { ip = "10.0.10.250", tags = ["exposed-services"] }
      mqtt               = { ip = "10.0.10.252", tags = ["exposed-services"] }
      minecraft          = { ip = "10.0.10.253", tags = ["exposed-services"] }
    }

    Utils = {
      zimaboard = { ip = "10.0.20.10", mac = "00:E0:4C:69:DB:DF", tags = ["utils-cluster"] }
      # zimaboard22 = { ip = "10.0.20.11", mac = "00:E0:4C:69:DB:E0" }

      # LoadBalancer IPs on the utils cluster
      onepassword-connect = { ip = "10.0.20.18" }
      registry-gateway    = { ip = "10.0.20.19" }
      keycloak-gateway    = { ip = "10.0.20.20" }
    }

    Storage = {
      home-ops = { ip = "10.255.255.15", mac = "f4:52:14:87:14:90" }

      # Proxmox cluster
      pve02 = { ip = "10.255.255.22", mac = "00:07:43:32:f4:b0" }
      pve03 = { ip = "10.255.255.23", mac = "00:07:43:32:f4:70" }

      nas = { ip = "10.255.255.245", mac = "24:2F:D0:7F:FA:1F", tags = ["exposed-services"] }
    }

    Trusted = {
      bomkputer     = { ip = "192.168.69.68", mac = "24:4B:FE:52:D0:65" }
      mirkbook-dock = { ip = "192.168.69.69", mac = "00:E0:4C:70:B2:8C" }
      nas           = { ip = "192.168.69.245", mac = "BC:24:11:07:54:9A" }
    }

    Untrusted = {
      mirkdesk-pi   = { ip = "192.168.42.69", mac = "E4:5F:01:03:61:34" }
      livingroom-pi = { ip = "192.168.42.70", mac = "DC:A6:32:37:D3:DC" }
      bomkprinter   = { ip = "192.168.42.180", mac = "58:05:D9:3C:0A:C1" }
      bambu-printer = { ip = "192.168.42.181", mac = "9C:04:B6:2C:E8:F6", tags = ["home-assistant-devices"] }
      gaming-pc     = { ip = "192.168.42.201", mac = "74:56:3C:9E:BF:1A" }
      smart-tv      = { ip = "192.168.42.250", mac = "4C:6B:B8:86:2E:E8", tags = ["home-assistant-devices"] }
      dehumidifier  = { ip = "192.168.42.251", mac = "38:1F:8D:A0:15:B7", tags = ["no-internet"] }
    }

    DMZ = {
      letiny = { ip = "172.16.30.10", mac = "90:2E:16:D1:E7:64" }

      # envoy-external on the public cluster (public-ops); the port-forward target
      envoy-external = { ip = "172.16.30.15" }
    }

    Guest = {}

    wg1 = {
      ashome          = { ip = "172.16.69.10", comment = "AS Home", routes = ["192.168.10.0/24"] }
      mirkphone       = { ip = "172.16.69.11", comment = "Mirkphone", tags = ["wireguard-trusted"] }
      soarephone      = { ip = "172.16.69.12", comment = "Cristi Soare Mobil" }
      vladputer       = { ip = "172.16.69.13", comment = "Vlad Computer" }
      mirkbook        = { ip = "172.16.69.14", comment = "Mirk MacBook", tags = ["wireguard-trusted"] }
      bomkphone       = { ip = "172.16.69.15", comment = "BomkiPhone" }
      mogavision      = { ip = "172.16.69.16", comment = "Televizor Moga" }
      anabook         = { ip = "172.16.69.17", comment = "Ana Book" }
      gradphone       = { ip = "172.16.69.18", comment = "Cristi Gradi Phone" }
      anaphone        = { ip = "172.16.69.19", comment = "Ana Phone" }
      sorinvienatv    = { ip = "172.16.69.20", comment = "Sorin TV Viena" }
      sorinvienamobil = { ip = "172.16.69.21", comment = "Sorin Mobil Viena" }
      soarebook       = { ip = "172.16.69.22", comment = "Cristi Soare MacBook" }
      soarepad        = { ip = "172.16.69.23", comment = "Cristi Soare iPad" }
    }
  }

  external = {
    dns_resolvers = {
      cloudflare = ["1.1.1.1", "1.0.0.1"]
      google     = ["8.8.8.8"]
    }

    # Source: https://www.cloudflare.com/ips-v4 (fetched 2026-12-20). Cloudflare changes these
    # rarely, but a new range missing here means visitors routed through it get dropped.
    cloudflare_proxy_ipv4 = [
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

  # ===============================================================================================
  # Derived values. Nothing below here should need editing.
  # ===============================================================================================

  # The router's own address on each VLAN, as a bare IP and in CIDR notation.
  router = {
    for k, v in local.vlans : k => {
      ip      = cidrhost(v.cidr, 1)
      address = "${cidrhost(v.cidr, 1)}/${split("/", v.cidr)[1]}"
    }
  }
  wireguard_router_address = "${cidrhost(local.wireguard.cidr, 1)}/${split("/", local.wireguard.cidr)[1]}"

  # tag => sorted list of the IPs of every host carrying it
  all_hosts = flatten([for net, hosts in local.hosts : [for name, h in hosts : h]])
  tagged = {
    for tag in distinct(flatten([for h in local.all_hosts : try(h.tags, [])])) :
    tag => sort([for h in local.all_hosts : h.ip if contains(try(h.tags, []), tag)])
  }
}
