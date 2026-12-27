# Forwards the device's log to a remote syslog server. Kept in this repo because
# terraform-modules-routeros has no logging module.
terraform {
  required_version = ">= 1.0"

  required_providers {
    routeros = {
      source  = "terraform-routeros/routeros"
      version = ">= 1.99.1"
    }
  }
}

variable "remote" {
  type        = string
  description = "IP address of the syslog server."
}

variable "remote_port" {
  type        = number
  default     = 514
  description = "UDP port of the syslog server."
}

variable "src_address" {
  type        = string
  description = "Address on this device the messages are sent from."
}

variable "prefix" {
  type        = string
  description = "Prefix for every message, normally the device name. RouterOS sends no app name, so without one the receiver takes the first word of the message instead."
}

variable "topics" {
  type        = set(string)
  default     = ["critical", "error", "info", "warning"]
  description = "Log topics to forward. One rule each: RouterOS only matches a rule when all its topics match."
}

resource "routeros_system_logging_action" "syslog" {
  name               = "syslog"
  target             = "remote"
  remote             = var.remote
  remote_port        = var.remote_port
  remote_protocol    = "udp"
  remote_log_format  = "syslog"
  src_address        = var.src_address
  syslog_time_format = "bsd-syslog"
}

resource "routeros_system_logging" "syslog" {
  for_each = var.topics

  action = routeros_system_logging_action.syslog.name
  prefix = var.prefix
  topics = [each.value]
}
