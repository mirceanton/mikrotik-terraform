# =================================================================================================
# Flows: what may enter and leave each VLAN. Anything not listed is dropped.
#
#   inbound    what others may reach on this VLAN
#                from  a list of sources: "Services" (a whole VLAN, or "wg1" for the VPN), a tag like
#                      "home-cluster", one host as "Storage/nas", "cloudflare" (an address list from
#                      firewall.hcl), or "internet"
#                to    a host or a tag on this VLAN
#   outbound   what this VLAN may reach outside the internal network
#                from  one host or tag on this VLAN; leave it out for the whole VLAN
#                to    "internet", "router", or an address list from firewall.hcl
#
# Traffic between two VLANs is always written once, as `inbound` of the VLAN it goes to.
#
# `allow` lists ports or ranges for `tcp` and `udp`, with ["any"] for all of them, and `icmp = true`
# for ping. `any = true` allows everything. `why` is shown on the router. Hosts and tags are defined
# in network.hcl.
#
# Not in here, but in firewall.hcl:
#   - Your own devices reach everything, the router included, so that a mistake in this file can't
#     lock you out: the hosts tagged `trusted-admin` (on Trusted) and `wireguard-trusted` (on the VPN).
#   - The guards, which no flow can override: DMZ and Guest never reach another VLAN or the router,
#     the internet never reaches a VLAN other than the DMZ, and hosts tagged `no-internet` never
#     reach the internet.
# =================================================================================================
locals {
  net = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals

  router_dns = {
    to    = "router"
    allow = { tcp = ["53"], udp = ["53"], icmp = true }
    why   = "DNS, and ping to the gateway"
  }
}

inputs = {
  inventory = {
    hosts = local.net.hosts
    tags  = local.net.tags
  }

  flows = {
    # =============================================================================================
    # DMZ: the public cluster. One way in, and only what the cluster needs to run on the way out.
    # Its own network policies (public-ops) limit each pod further.
    # =============================================================================================
    DMZ = {
      inbound = {
        "public-https" = {
          from  = ["cloudflare"]
          to    = "envoy-external"
          allow = { tcp = ["443"] }
          why   = "Public websites, proxied by Cloudflare (see the dstnat rule)"
        }
      }
      outbound = {
        "https" = {
          from  = "public-cluster"
          to    = "internet"
          allow = { tcp = ["443"] }
          why   = "Flux, image pulls, ACME and the Cloudflare API"
        }
        "dns" = {
          from  = "public-cluster"
          to    = "public-dns"
          allow = { tcp = ["53"], udp = ["53"] }
          why   = "Only the resolvers its DHCP hands out"
        }
        "ntp" = {
          from  = "public-cluster"
          to    = "internet"
          allow = { udp = ["123"] }
          why   = "Talos time sync"
        }
      }
    }

    # =============================================================================================
    # Guest
    # =============================================================================================
    Guest = {
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "All that guests get" }
      }
    }

    # =============================================================================================
    # Trusted: wired computers. The ones tagged `trusted-admin` don't need any of this.
    # =============================================================================================
    Trusted = {
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "Internet access" }
        "router"   = local.router_dns
      }
    }

    # =============================================================================================
    # Untrusted: IoT, printers, TVs and other clients
    # =============================================================================================
    Untrusted = {
      inbound = {
        "home-assistant" = {
          from  = ["home-cluster"]
          to    = "home-assistant-devices"
          allow = { tcp = ["any"] }
          why   = "Home Assistant integrations (bambu_lab MQTT/FTPS/camera, androidtv_remote)"
        }
        "gaming-pc-ssh" = {
          from  = ["home-cluster"]
          to    = "gaming-pc"
          allow = { tcp = ["22"] }
          why   = "Home Assistant Strata switch"
        }
        "gaming-pc-ai" = {
          from  = ["home-cluster"]
          to    = "gaming-pc"
          allow = { tcp = ["8080-8084"] }
          why   = "AgentGateway -> Strata (8080), TEI (8081-8082), rerank proxy (8083), Speaches (8084)"
        }
        "printer" = {
          from  = ["Trusted"]
          to    = "bomkprinter"
          allow = { tcp = ["80", "443", "515", "631", "1865", "9100"], udp = ["161", "3289"], icmp = true }
          why   = "Epson printer: printing, scanning (1865), status (161), discovery (3289) and its web page"
        }
      }
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "Internet access" }
        "router"   = local.router_dns
      }
    }

    # =============================================================================================
    # Management: network gear, BMCs and KVMs
    # =============================================================================================
    Management = {
      inbound = {
        "nas-api" = {
          from  = ["utils-cluster"]
          to    = "nas"
          allow = { tcp = ["443"] }
          why   = "gruntled (truenas-terraform) and the TrueNAS MCP -> TrueNAS API"
        }
        "nas-ipmi" = {
          from  = ["utils-cluster"]
          to    = "bmc-nas"
          allow = { udp = ["623"] }
          why   = "ipmi-exporter -> NAS BMC (RMCP+)"
        }
        "zigbee" = {
          from  = ["home-cluster"]
          to    = "sonoff-dongle-max"
          allow = { tcp = ["6638"], icmp = true }
          why   = "zigbee2mqtt -> coordinator, and the ping probe that gates it via KEDA"
        }
        "mikrotik-api" = {
          from  = ["utils-cluster"]
          to    = "mikrotik-devices"
          allow = { tcp = ["443"] }
          why   = "gruntled (Terragrunt) -> REST API"
        }
        "mikrotik-metrics" = {
          from  = ["utils-cluster"]
          to    = "mikrotik-devices"
          allow = { tcp = ["8729"] }
          why   = "MikroTik exporter -> API-SSL"
        }
        "mikrotik-ssh" = {
          from  = ["utils-cluster"]
          to    = "mikrotik-devices"
          allow = { tcp = ["22"] }
          why   = "MikroTik MCP (read-only)"
        }
      }
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "Updates" }
        "router"   = local.router_dns
        "capsman" = {
          from  = "cap-ax"
          to    = "router"
          allow = { tcp = ["5246"], udp = ["5246-5247"] } # control connection, and finding the router
          why   = "The access point gets its WiFi settings from the router (CAPsMAN)"
        }
      }
    }

    # =============================================================================================
    # Services: the home cluster
    # =============================================================================================
    Services = {
      inbound = {
        "web" = {
          from  = ["Trusted", "Untrusted", "wg1"]
          to    = "kubernetes-gateway"
          allow = { tcp = ["80", "443"], udp = ["443"] }
          why   = "Web apps on the home cluster (UDP is HTTP/3)"
        }
        "mqtt" = {
          from  = ["Untrusted", "wg1"]
          to    = "mqtt"
          allow = { tcp = ["1883"] }
          why   = "Smart home devices -> MQTT broker"
        }
        "minecraft" = {
          from  = ["Trusted", "Untrusted", "wg1"]
          to    = "minecraft"
          allow = { tcp = ["25565"] }
          why   = "Minecraft server"
        }
      }
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "Internet access" }
        "router"   = local.router_dns
        "router-api" = {
          from  = "home-cluster"
          to    = "router"
          allow = { tcp = ["443"] }
          why   = "external-dns (mikrotik webhook)"
        }
      }
    }

    # =============================================================================================
    # Utils: the utils cluster
    # =============================================================================================
    Utils = {
      inbound = {
        "onepassword" = {
          from  = ["home-cluster"]
          to    = "onepassword-connect"
          allow = { tcp = ["443"] }
          why   = "external-secrets -> 1Password Connect"
        }
        "registry" = {
          from  = ["home-cluster"]
          to    = "registry-gateway"
          allow = { tcp = ["443"] }
          why   = "Image pulls from the registry"
        }
        "keycloak" = {
          from  = ["home-cluster"]
          to    = "keycloak-gateway"
          allow = { tcp = ["443"] }
          why   = "Home Envoy -> Keycloak"
        }
        "garage" = {
          from  = ["home-cluster"]
          to    = "garage-gateway"
          allow = { tcp = ["443"] }
          why   = "Home cluster backups -> Garage"
        }
        "syslog-mikrotik" = {
          from  = ["mikrotik-devices"]
          to    = "victoria-logs"
          allow = { udp = ["514"] }
          why   = "Switch and AP logs"
        }
        "syslog-nas" = {
          from  = ["Storage/nas"]
          to    = "victoria-logs"
          allow = { tcp = ["514"] }
          why   = "TrueNAS logs"
        }
      }
      outbound = {
        "internet" = { to = "internet", allow = { any = true }, why = "Internet access" }
        "router"   = local.router_dns
        "router-api" = {
          from  = "utils-cluster"
          to    = "router"
          allow = { tcp = ["443"] }
          why   = "external-dns (mikrotik webhook) and gruntled (Terragrunt)"
        }
        "router-metrics" = {
          from  = "utils-cluster"
          to    = "router"
          allow = { tcp = ["8729"] }
          why   = "MikroTik exporter -> API-SSL"
        }
        "router-ssh" = {
          from  = "utils-cluster"
          to    = "router"
          allow = { tcp = ["22"] }
          why   = "MikroTik MCP (read-only)"
        }
      }
    }

    # =============================================================================================
    # Storage: the NAS
    # =============================================================================================
    Storage = {
      inbound = {
        "nas-shares" = {
          from  = ["Trusted", "Untrusted", "wg1"]
          to    = "nas"
          allow = { tcp = ["445"], icmp = true }
          why   = "SMB shares, and ping"
        }
        "nas-nfs" = {
          from  = ["home-cluster"]
          to    = "nas"
          allow = { tcp = ["2049"] }
          why   = "NFS volumes of the home cluster"
        }
        "nas-iscsi" = {
          from  = ["utils-cluster"]
          to    = "nas"
          allow = { tcp = ["3260"] }
          why   = "Garage volumes, over iSCSI"
        }
        "nas-metrics" = {
          from  = ["utils-cluster"]
          to    = "nas"
          allow = { tcp = ["8080", "9100", "9633"] }
          why   = "Prometheus -> cadvisor, node-exporter, smartctl-exporter"
        }
        "nas-ui" = {
          from  = ["utils-cluster"]
          to    = "nas-ui"
          allow = { tcp = ["443"] }
          why   = "truenas-terraform and the TrueNAS MCP -> TrueNAS API"
        }
      }
      outbound = {
        "internet" = {
          from  = "nas"
          to    = "internet"
          allow = { any = true }
          why   = "NAS updates, cloud sync and mail"
        }
        "router" = local.router_dns
      }
    }

    # =============================================================================================
    # VPN peers, and the LANs behind them
    # =============================================================================================
    wg1 = {
      outbound = {
        "router" = local.router_dns
      }
    }
  }
}
