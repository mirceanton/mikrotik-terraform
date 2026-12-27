# router

The whole router in one module: [`base`](../base), which is all a switch needs, plus DHCP, DNS, the
firewall, the PPPoE uplink, WiFi (CAPsMAN), WireGuard, static routes and some hardening.

Each area has its own file. Only DHCP is a [submodule](modules/dhcp-server), as it is repeated for
every VLAN. Everything is in one state, so removing an entry from an input destroys it.

See [variables.tf](variables.tf) for the inputs, and
[`router-rb5009`](../../infrastructure/mikrotik/router-rb5009) for the unit that uses it.
