# =================================================================================================
# One DHCP server per VLAN. Each entry also creates the router's own address on that VLAN (.1), and
# a DNS record for every static lease. Deleting an entry destroys all of it.
#
# Careful with Management: its .1 is the address OpenTofu reaches the router on.
# =================================================================================================
locals {
  public_dns = ["1.1.1.1", "1.0.0.1", "8.8.8.8"]

  dhcp_servers = {
    Management = {
      network   = "10.0.0.0/24"
      dhcp_pool = "10.0.0.195-10.0.0.199"
      domain    = "mgmt.h.mirceanton.com"

      static_leases = {
        # Network Infrastructure
        "10.0.0.4" = { name = "hex", mac = "F4:1E:57:31:05:41" }
        "10.0.0.5" = { name = "cap-ax", mac = "D4:01:C3:01:26:EB" }
        "10.0.0.6" = { name = "crs310", mac = "38:32:7A:57:63:EC" }

        # BMCs and KVMs
        "10.0.0.8"  = { name = "comet-x", mac = "94:83:C4:F4:74:EC" }
        "10.0.0.10" = { name = "bmc-nas", mac = "3C:EC:EF:39:1B:70" }

        "10.0.0.15" = { name = "home-ops", mac = "74:56:3c:9e:bf:1a" }

        # Proxmox Cluster
        "10.0.0.22" = { name = "pve02", mac = "74:56:3c:99:5b:ce" }
        "10.0.0.23" = { name = "pve03", mac = "74:56:3c:b2:e5:a8" }

        # Other Devices
        "10.0.0.99"  = { name = "sonoff-dongle-max", mac = "94:54:C5:27:FC:DB" }
        "10.0.0.245" = { name = "nas", mac = "3C:EC:EF:20:BE:42" }
      }
    }

    # HomeOps Cluster
    Services = {
      network   = "10.0.10.0/24"
      dhcp_pool = "10.0.10.195-10.0.10.199"
      domain    = "svc.h.mirceanton.com"

      static_leases = {
        "10.0.10.10" = { name = "pn64", mac = "08:BF:B8:69:9D:C8" }
        "10.0.10.15" = { name = "home-ops", mac = "F4:52:14:87:14:90" }
      }
    }

    # Utils Cluster
    Utils = {
      network   = "10.0.20.0/24"
      dhcp_pool = "10.0.20.195-10.0.20.199"
      domain    = "utils.h.mirceanton.com"

      static_leases = {
        "10.0.20.10" = { name = "zimaboard", mac = "00:E0:4C:69:DB:DF" }
        # "10.0.20.11" = { name = "zimaboard22", mac = "00:E0:4C:69:DB:E0" }
      }
    }

    # NAS
    Storage = {
      network   = "10.255.255.0/24"
      dhcp_pool = "10.255.255.195-10.255.255.199"
      domain    = "stor.h.mirceanton.com"

      static_leases = {
        "10.255.255.15" = { name = "home-ops", mac = "f4:52:14:87:14:90" }

        # Proxmox Cluster
        "10.255.255.22" = { name = "pve02", mac = "00:07:43:32:f4:b0" }
        "10.255.255.23" = { name = "pve03", mac = "00:07:43:32:f4:70" }

        # Other Devices
        "10.255.255.245" = { name = "nas", mac = "24:2F:D0:7F:FA:1F" }
      }
    }

    Trusted = {
      network   = "192.168.69.0/24"
      dhcp_pool = "192.168.69.190-192.168.69.199"
      domain    = "trst.h.mirceanton.com"

      static_leases = {
        "192.168.69.68"  = { name = "bomkputer", mac = "24:4B:FE:52:D0:65" }
        "192.168.69.69"  = { name = "mirkbook-dock", mac = "00:E0:4C:70:B2:8C" }
        "192.168.69.245" = { name = "nas", mac = "BC:24:11:07:54:9A" }
      }
    }

    Untrusted = {
      network   = "192.168.42.0/24"
      dhcp_pool = "192.168.42.100-192.168.42.199"
      domain    = "utrst.h.mirceanton.com"

      static_leases = {
        "192.168.42.69"  = { name = "mirkdesk-pi", mac = "E4:5F:01:03:61:34" }
        "192.168.42.70"  = { name = "livingroom-pi", mac = "DC:A6:32:37:D3:DC" }
        "192.168.42.180" = { name = "bomkprinter", mac = "58:05:D9:3C:0A:C1" }
        "192.168.42.181" = { name = "bambu-printer", mac = "9C:04:B6:2C:E8:F6" }
        "192.168.42.201" = { name = "gaming-pc", mac = "74:56:3C:9E:BF:1A" }
        "192.168.42.250" = { name = "smart-tv", mac = "4C:6B:B8:86:2E:E8" }
        "192.168.42.251" = { name = "dehumidifier", mac = "38:1F:8D:A0:15:B7" }
      }
    }

    # Public Cluster
    DMZ = {
      network     = "172.16.30.0/24"
      dhcp_pool   = "172.16.30.195-172.16.30.199"
      domain      = "dmz.h.mirceanton.com"
      dns_servers = local.public_dns

      static_leases = {
        "172.16.30.10" = { name = "letiny", mac = "90:2E:16:D1:E7:64" }
      }
    }

    Guest = {
      network     = "172.16.42.0/24"
      dhcp_pool   = "172.16.42.10-172.16.42.250"
      domain      = "gst.h.mirceanton.com"
      dns_servers = local.public_dns
    }
  }
}

module "dhcp" {
  source   = "../../../modules/dhcp-server"
  for_each = local.dhcp_servers

  interface     = local.vlan[each.key]
  network       = each.value.network
  address       = "${cidrhost(each.value.network, 1)}/${split("/", each.value.network)[1]}"
  gateway       = cidrhost(each.value.network, 1)
  dhcp_pool     = [each.value.dhcp_pool]
  dns_servers   = try(each.value.dns_servers, [cidrhost(each.value.network, 1)])
  domain        = each.value.domain
  static_leases = try(each.value.static_leases, {})
}
