# =================================================================================================
# Internet uplink
# =================================================================================================
inputs = {
  wan = {
    name      = "PPPoE-Digi"
    comment   = "Digi PPPoE Client"
    interface = "ether8"
  }
  pppoe_username = get_env("PPPOE_USERNAME")
  pppoe_password = get_env("PPPOE_PASSWORD")
}
