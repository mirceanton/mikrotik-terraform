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
#   - Trusted and the VPN peers tagged `wireguard-trusted` reach everything, and Management reaches
#     the router, so that a mistake in this file can't lock you out.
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
        "livingroom-pi-ping" = {
          from  = ["home-cluster"]
          to    = "livingroom-pi"
          allow = { icmp = true }
          why   = "Blackbox ping probe"
        }
        "livingroom-pi-metrics" = {
          from  = ["utils-cluster"]
          to    = "livingroom-pi"
          allow = { tcp = ["9100"] }
          why   = "Prometheus -> node-exporter"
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
          from  = ["home-cluster", "utils-cluster"]
          to    = "nas"
          allow = { tcp = ["443"] }
          why   = "GitHub runners (truenas-terraform) -> TrueNAS API"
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
          why   = "GitHub runners (Terragrunt CD) -> REST API"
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
      }
    }

    # =============================================================================================
    # Services: the home cluster
    # =============================================================================================
    Services = {
      inbound = {
        "web" = {
          from  = ["Untrusted", "Management", "wg1"]
          to    = "kubernetes-gateway"
          allow = { any = true }
          why   = "Web apps on the home cluster"
        }
        "mqtt" = {
          from  = ["Untrusted", "Management", "wg1"]
          to    = "mqtt"
          allow = { any = true }
          why   = "Smart home devices -> MQTT broker"
        }
        "minecraft" = {
          from  = ["Untrusted", "Management", "wg1"]
          to    = "minecraft"
          allow = { any = true }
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
          why   = "external-dns (mikrotik webhook) and Terragrunt CD"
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
        "nas" = {
          from  = ["Untrusted", "Management", "wg1"]
          to    = "nas"
          allow = { any = true }
          why   = "File shares"
        }
        "nas-nfs" = {
          from  = ["Services", "Utils"]
          to    = "nas"
          allow = { tcp = ["2049"] }
          why   = "NFS volumes of the clusters"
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
        "nas-https" = {
          from  = ["home-cluster"]
          to    = "nas"
          allow = { tcp = ["443"] }
          why   = "Not known to be used"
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
