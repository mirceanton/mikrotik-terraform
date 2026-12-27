# =================================================================================================
# Remote Syslog Target
# https://registry.terraform.io/providers/terraform-routeros/routeros/latest/docs/resources/system_logging_action
# =================================================================================================
resource "routeros_system_logging_action" "syslog" {
  count = var.syslog != null ? 1 : 0

  name               = "syslog"
  target             = "remote"
  remote             = var.syslog.remote
  remote_port        = var.syslog.remote_port
  remote_protocol    = "udp"
  remote_log_format  = "syslog"
  src_address        = var.syslog.src_address
  syslog_time_format = "bsd-syslog"
}


# =================================================================================================
# Forwarding Rules
# https://registry.terraform.io/providers/terraform-routeros/routeros/latest/docs/resources/system_logging
# =================================================================================================
resource "routeros_system_logging" "syslog" {
  # One rule per topic: RouterOS only matches a rule when all its topics match.
  for_each = var.syslog != null ? var.syslog.topics : toset([])

  action = routeros_system_logging_action.syslog[0].name
  # RouterOS sends no app name, so without a prefix the receiver takes the first word of the message instead.
  prefix = coalesce(var.syslog.prefix, var.hostname)
  topics = [each.value]
}
