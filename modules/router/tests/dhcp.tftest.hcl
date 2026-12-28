mock_provider "routeros" {}

variables {
  base = {
    hostname                 = "router"
    timezone                 = "UTC"
    ntp_servers              = ["192.0.2.1"]
    disable_ipv6             = true
    ip_services              = {}
    mac_server_interfaces    = "none"
    users                    = {}
    groups                   = {}
    ethernet_interfaces      = {}
    certificate_common_name  = "router"
    certificate_country      = "XX"
    certificate_locality     = "Test"
    certificate_organization = "Test"
    certificate_unit         = "Test"

    vlans = {
      Servers = { name = "Servers", vlan_id = 10 }
      Storage = { name = "Storage", vlan_id = 20 }
    }
  }

  wan              = { name = "wan", interface = "ether1" }
  pppoe_username   = "test"
  pppoe_password   = "test"
  dns              = { upstream_servers = ["192.0.2.53"] }
  wifi             = { country = "Romania", networks = {} }
  wifi_passphrases = {}
  wireguard_server = { name = "wg1", address = "172.16.0.1/24" }

  dhcp_servers = {
    Servers = {
      network   = "10.0.10.0/24"
      dhcp_pool = "10.0.10.195-10.0.10.199"
      domain    = "servers.example.com"
    }
    Storage = {
      gateway   = false
      network   = "10.0.20.0/24"
      dhcp_pool = "10.0.20.195-10.0.20.199"
      domain    = "storage.example.com"
    }
  }
}

run "gateway_per_vlan" {
  command = plan

  assert {
    condition     = module.dhcp["Servers"].gateway == "10.0.10.1"
    error_message = "A VLAN hands out the router as its gateway by default."
  }

  assert {
    condition     = module.dhcp["Storage"].gateway == null
    error_message = "A VLAN with `gateway = false` hands out no gateway."
  }
}
