# router

The whole router in one module: [`base`](../base), which is all a switch needs, plus DHCP, DNS, the
firewall, the PPPoE uplink, WiFi (CAPsMAN), WireGuard, static routes and some hardening.

Each area has its own file. Only DHCP is a [submodule](modules/dhcp-server), as it is repeated for
every VLAN. Everything is in one state, so removing an entry from an input destroys it.

## Firewall

Filter rules come from two inputs:

- `flows` say what may enter (`inbound`) and leave (`outbound`) each network, by the names in
  `inventory`. The module works out the interfaces, chain, position and name of their rules
  ([firewall_flows.tf](firewall_flows.tf)). Traffic between two networks is always an inbound flow of
  the one it goes to, so there is one place to look for it.
- `firewall.filter_rules` are written out rule by rule, for everything that isn't a flow: guards,
  connection tracking and admin access. A drop with an `order` below 5000 is a guard, which no flow
  can override. Above it there is only the final drop of each chain.

Names that don't exist, flows in the wrong place and flows that don't say what they allow are
rejected when planning. [`tests`](tests) covers this without a device or secrets: run `tofu test`
in this folder.

## Inputs

See [variables.tf](variables.tf) for the inputs, and
[`router-rb5009`](../../infrastructure/mikrotik/router-rb5009) for the unit that uses it.
