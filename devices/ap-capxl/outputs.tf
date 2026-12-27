# Read by the 1password units
output "user_passwords" {
  description = "Map of RouterOS usernames to their passwords."
  value       = module.base.user_passwords
  sensitive   = true
}
