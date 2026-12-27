# router

The whole router in one module: [`base`](../base), which is all a switch needs, plus DHCP, DNS, the
firewall, the PPPoE uplink, WiFi (CAPsMAN), WireGuard and static routes.

It builds on the [`dhcp-server`](../dhcp-server), [`dns-server`](../dns-server),
[`firewall`](../firewall) and [`capsman`](../capsman) modules, and takes care of the order in which
things are created. Everything is in one state, so removing an entry from an input destroys it.

See [variables.tf](variables.tf) for the inputs, and
[`router-rb5009`](../../infrastructure/mikrotik/router-rb5009) for the unit that uses it.
