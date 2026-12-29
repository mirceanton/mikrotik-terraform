locals {
  net = read_terragrunt_config("${get_terragrunt_dir()}/network.hcl").locals # sits next to this file

  timezone       = "Europe/Bucharest"
  cloudflare_ntp = "time.cloudflare.com"

  syslog_server = local.net.hosts.Utils["victoria-logs"].ip

  # ===============================================================================================
  # Devices (unit directory name -> management address)
  # ===============================================================================================
  devices = {
    router-rb5009 = local.net.router.Management
    switch-hex    = local.net.hosts.Management.hex.ip
    ap-capxl      = local.net.hosts.Management["cap-ax"].ip
    switch-crs310 = local.net.hosts.Management.crs310.ip
  }

  # ===============================================================================================
  # Certificate Defaults
  # ===============================================================================================
  certificate_country      = "RO"
  certificate_locality     = "BUC"
  certificate_organization = "MIRCEANTON"
  certificate_unit         = "HOME"

  # ===============================================================================================
  # Device Defaults
  # ===============================================================================================
  disable_ipv6          = true
  mac_server_interfaces = "none"

  # ===============================================================================================
  # Default Groups and Users
  # =============================================================================================== 
  default_groups = {
    metrics      = { policies = ["api", "read"], comment = "Metrics collection group" }
    mcp-readonly = { policies = ["ssh", "read"], comment = "Read-only group for the MikroTik MCP (SSH)" }
  }
  default_users = {
    metrics = { group = "metrics", comment = "Prometheus metrics user", inactivity_policy = "logout", inactivity_timeout = "00:05:00" }
    mircea  = { group = "full", comment = "me, lol", inactivity_policy = "logout", inactivity_timeout = "00:05:00" }
    mcp-readonly = {
      group              = "mcp-readonly"
      comment            = "Read-only user for the MikroTik MCP on the utils cluster"
      address            = join(",", [for ip in local.net.tagged["utils-cluster"] : "${ip}/32"])
      inactivity_policy  = "logout"
      inactivity_timeout = "00:05:00"
    }
  }

  # ===============================================================================================
  # IP Services
  # ===============================================================================================
  # Kept here rather than relying on the module defaults because the module's `ip_services`
  # variable has no merge semantics: an incomplete map drops the omitted services out of the
  # module's for_each, so they would no longer be managed. `ssh` is enabled for the read-only
  # `mcp-readonly` account, which the SSH-only MikroTik MCP logs in with; every other value is
  # unchanged from the module default (v0.4.0).
  ip_services = {
    "api"     = { enabled = false, port = 8728 }
    "api-ssl" = { enabled = true, port = 8729 }
    "ftp"     = { enabled = false, port = 21 }
    "ssh"     = { enabled = true, port = 22 }
    "telnet"  = { enabled = false, port = 23 }
    "winbox"  = { enabled = true, port = 8291 }
    "www"     = { enabled = false, port = 80 }
    "www-ssl" = { enabled = true, port = 443 }
  }

  # ===============================================================================================
  # VLAN Definitions 
  # =============================================================================================== 
  all_vlans                = keys(local.vlans)
  all_but_management_vlans = [for name, vlan in local.vlans : vlan.name if name != "Management"]
  # Defined in network.hcl, reduced to what the base module takes
  vlans = { for key, vlan in local.net.vlans : key => { name = vlan.name, vlan_id = vlan.vlan_id } }
}
