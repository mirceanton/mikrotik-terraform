locals {
  net               = read_terragrunt_config(find_in_parent_folders("network.hcl")).locals
  mikrotik_hostname = local.net.hosts.Management["cap-ax"].ip
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "routeros" {
      hosturl  = "https://${local.mikrotik_hostname}"
      username = "${get_env("MIKROTIK_USERNAME")}"
      password = "${get_env("MIKROTIK_PASSWORD")}"
      insecure = true
    }
  EOF
}