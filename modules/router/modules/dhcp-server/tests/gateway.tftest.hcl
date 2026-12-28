mock_provider "routeros" {}

variables {
  interface   = "Servers"
  network     = "10.0.20.0/24"
  address     = "10.0.20.1/24"
  dhcp_pool   = ["10.0.20.195-10.0.20.199"]
  dns_servers = ["10.0.20.1"]
}

run "hands_out_the_gateway" {
  command = plan

  variables { gateway = "10.0.20.1" }

  assert {
    condition     = routeros_ip_dhcp_server_network.this.gateway == "10.0.20.1"
    error_message = "Clients should get the given gateway."
  }
}

run "without_a_gateway" {
  command = plan

  assert {
    condition     = routeros_ip_dhcp_server_network.this.gateway == null
    error_message = "Clients should get no gateway, not one derived from the network."
  }

  assert {
    condition     = routeros_ip_address.this.address == "10.0.20.1/24" && routeros_ip_dhcp_server_network.this.dns_server == tolist(["10.0.20.1"])
    error_message = "The router should keep its address, and still be the DNS server."
  }
}
