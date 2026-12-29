# =================================================================================================
# Firewall guards, admin access and NAT. What may enter and leave each VLAN is in flows.hcl.
#
# Filter and NAT rules are evaluated by `order`; they are identified by name, so changing an `order`
# only moves the rule. Flows sit at 5000: a drop below that is a guard no flow can override, and only
# the final drop of each chain goes above it.
# =================================================================================================
locals {
  net  = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals # every IP, by name
  vlan = { for key, vlan in local.net.vlans : key => vlan.name }

  wan_interface       = read_terragrunt_config("${get_terragrunt_dir()}/wan.hcl").inputs.wan.name
  wireguard_interface = local.net.wireguard.interface
}

inputs = {
  firewall = {
    # On top of the ones generated from the tags in network.hcl
    address_lists = {
      "cloudflare" = {
        comment   = "Cloudflare proxy ranges, the only internet addresses that may reach the DMZ"
        addresses = local.net.external.cloudflare_proxy_ipv4
      }
      "public-dns" = {
        comment   = "Public DNS resolvers handed out by DHCP on DMZ and Guest"
        addresses = flatten(values(local.net.external.dns_resolvers))
      }
    }

    interface_lists = {
      WAN = {
        comment    = "All Public-Facing Interfaces"
        interfaces = [local.wan_interface]
      }

      # TEMPORARY: no rule uses these any more. The rules that did are deleted last, after the flows are
      # in place, while list members are deleted first. Removing both in one apply would cut most VLANs
      # off until it is done, for good if it fails. Remove these once the flows have been applied.
      LAN = {
        comment    = "All Local Interfaces"
        interfaces = concat(["bridge", local.wireguard_interface], values(local.vlan))
      }
      INTERNET_ONLY = {
        comment = "VLANs with internet-only access"
        interfaces = [
          local.vlan.Guest,
          local.vlan.Untrusted,
          local.vlan.Management,
          local.vlan.Services,
          local.vlan.Utils,
          local.vlan.DMZ,
          local.vlan.Trusted, # new: the final drops start to cover Trusted before the flows are in place
        ]
      }
      NFS_CLIENTS = {
        comment    = "VLANs allowed NFS access to the NAS"
        interfaces = [local.vlan.Services, local.vlan.Utils]
      }
      CLIENTS = {
        comment    = "VLANs allowed limited access to exposed services"
        interfaces = [local.vlan.Untrusted, local.vlan.Management, local.wireguard_interface]
      }
    }

    nat_rules = {
      "masquerade-wan" = {
        chain              = "srcnat"
        action             = "masquerade"
        out_interface_list = "WAN"
        order              = 100
      }
      # HTTPS only, so Cloudflare needs "Always Use HTTPS" and SSL "Full (strict)". Connections from
      # anywhere else aren't forwarded: they go to the router itself, which drops them.
      "dstnat-cloudflare-to-dmz-gateway" = {
        comment           = "Cloudflare-proxied HTTPS -> envoy-external on the public cluster"
        chain             = "dstnat"
        action            = "dst-nat"
        protocol          = "tcp"
        dst_port          = "443"
        in_interface_list = "WAN"
        src_address_list  = "cloudflare"
        to_addresses      = local.net.hosts.DMZ["envoy-external"].ip
        order             = 200
      }
    }

    filter_rules = {
      # =========================================================================
      # Connection tracking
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
      # The NAS answers for its Management address over Storage, so the router only sees half of the
      # connection. Can go once the NAS UI is only used on Storage.
      "asymmetric-routing-fix-wg-to-mgmt" = {
        chain            = "forward"
        action           = "accept"
        connection_state = "invalid"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
        out_interface    = local.vlan.Management
        order            = 120
      }
      "drop-invalid-forward" = {
        chain            = "forward"
        action           = "drop"
        connection_state = "invalid"
        order            = 130
      }

      "accept-capsman-loopback" = {
        chain        = "input"
        action       = "accept"
        in_interface = "lo"
        dst_address  = "127.0.0.1"
        order        = 200
      }
      "accept-router-established-related-untracked" = {
        chain            = "input"
        action           = "accept"
        connection_state = "established,related,untracked"
        order            = 210
      }

      # =========================================================================
      # Guards on the router itself
      # =========================================================================
      "allow-dhcp" = {
        comment           = "Every VLAN gets its addresses from the router"
        chain             = "input"
        action            = "accept"
        protocol          = "udp"
        dst_port          = "67"
        in_interface_list = "!WAN"
        order             = 300
      }
      "drop-DMZ-to-router" = {
        comment      = "Guard: the DMZ gets nothing but DHCP from the router"
        chain        = "input"
        action       = "drop"
        in_interface = local.vlan.DMZ
        order        = 310
      }
      "allow-Guest-ping-router" = {
        chain        = "input"
        action       = "accept"
        protocol     = "icmp"
        in_interface = local.vlan.Guest
        order        = 320
      }
      "drop-Guest-to-router" = {
        comment      = "Guard: guests get nothing but DHCP and ping from the router"
        chain        = "input"
        action       = "drop"
        in_interface = local.vlan.Guest
        order        = 321
      }
      # Applies to everyone, Trusted included
      "drop-admin-services-off-mgmt-ip" = {
        comment     = "Guard: SSH, web, Winbox and API only answer on the Management address"
        chain       = "input"
        action      = "drop"
        protocol    = "tcp"
        dst_port    = "22,80,443,8291,8728,8729"
        dst_address = "!${local.net.router.Management}"
        order       = 330
      }
      "allow-wireguard-input" = {
        chain    = "input"
        action   = "accept"
        protocol = "udp"
        dst_port = "13231"
        order    = 340
      }

      # =========================================================================
      # Guards between networks
      # =========================================================================
      "drop-DMZ-to-internal" = {
        comment            = "Guard: the DMZ only ever reaches the internet"
        chain              = "forward"
        action             = "drop"
        in_interface       = local.vlan.DMZ
        out_interface_list = "!WAN"
        order              = 400
      }
      "drop-Guest-to-internal" = {
        comment            = "Guard: guests only ever reach the internet"
        chain              = "forward"
        action             = "drop"
        in_interface       = local.vlan.Guest
        out_interface_list = "!WAN"
        order              = 410
      }
      "drop-internet-to-internal" = {
        comment           = "Guard: only the DMZ can be exposed to the internet"
        chain             = "forward"
        action            = "drop"
        in_interface_list = "WAN"
        out_interface     = "!${local.vlan.DMZ}"
        order             = 420
      }

      # =========================================================================
      # Admin access, for your own devices only. This is kept out of flows.hcl so that a mistake there
      # can't lock you out.
      # =========================================================================
      "allow-WG-TRUSTED-input" = {
        chain            = "input"
        action           = "accept"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
        order            = 1200
      }
      "allow-TRUSTED-ADMIN-input" = {
        chain            = "input"
        action           = "accept"
        in_interface     = local.vlan.Trusted
        src_address_list = "trusted-admin"
        order            = 1210
      }
      "allow-WG-TRUSTED-to-everything" = {
        chain            = "forward"
        action           = "accept"
        in_interface     = local.wireguard_interface
        src_address_list = "wireguard-trusted"
        order            = 1300
      }
      "allow-TRUSTED-ADMIN-to-everything" = {
        chain            = "forward"
        action           = "accept"
        in_interface     = local.vlan.Trusted
        src_address_list = "trusted-admin"
        order            = 1310
      }

      "drop-no-internet-to-internet" = {
        comment            = "Guard: hosts tagged no-internet, whatever their VLAN may do"
        chain              = "forward"
        action             = "drop"
        src_address_list   = "no-internet"
        out_interface_list = "WAN"
        order              = 1400
      }

      # =========================================================================
      # Default deny
      # =========================================================================
      "drop-all-forward" = {
        chain  = "forward"
        action = "drop"
        order  = 9000
      }
      "drop-all-input" = {
        chain  = "input"
        action = "drop"
        order  = 9010
      }
    }
  }
}
