# Read by the 1password and cloudflare units
output "user_passwords" {
  description = "Map of RouterOS usernames to their passwords."
  value       = module.base.user_passwords
  sensitive   = true
}

output "wifi_passphrases" {
  description = "Map of WiFi network keys to their passphrases."
  value       = module.capsman.wifi_passphrases
  sensitive   = true
}

output "wireguard_server" {
  description = "WireGuard server key pair."
  sensitive   = true
  value = {
    public_key  = routeros_interface_wireguard.server.public_key
    private_key = routeros_interface_wireguard.server.private_key
  }
}

output "wireguard_peers" {
  description = "Map of WireGuard peer names to their key pairs."
  sensitive   = true
  value = {
    for name, k in routeros_wireguard_keys.peers : name => {
      public_key  = k.keys[0].public
      private_key = k.keys[0].private
    }
  }
}

output "ddns_name" {
  description = "The router's MikroTik Cloud DDNS hostname."
  value       = routeros_ip_cloud.ddns.dns_name
  sensitive   = true
}
