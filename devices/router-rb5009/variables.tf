variable "base" {
  type        = any
  description = "Inputs for the base module that are the same on every device (see infrastructure/mikrotik/device.hcl)."
}

variable "pppoe_username" {
  type        = string
  sensitive   = true
  description = "PPPoE username from the ISP."
}

variable "pppoe_password" {
  type        = string
  sensitive   = true
  description = "PPPoE password from the ISP."
}
