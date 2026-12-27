# =================================================================================================
# DNS server. Records for static DHCP leases come from dhcp.hcl; this is everything else.
# =================================================================================================
inputs = {
  dns = {
    upstream_servers = ["1.1.1.1", "8.8.8.8"]
    adlist_url       = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"

    static_records = {
      "bomkprinter.home.mirceanton.com" = { cname = "bomkprinter.utrst.h.mirceanton.com", type = "CNAME", comment = "Bomk Printer" }
    }
  }
}
