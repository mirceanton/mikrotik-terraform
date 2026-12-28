# Home network

The home network this repo manages: its VLANs, the hosts on them, and who may talk to whom.

## Language

**Inventory**:
The single record of every VLAN, host and address on the network.

**Host**:
A named address on one VLAN. A machine on two VLANs is two hosts, so a host is always named together with its VLAN.
_Avoid_: Device (that is a MikroTik this repo manages)

**Tag**:
A label on hosts that share a role, whichever VLANs they are on. Tags are the only grouping a flow can name; it never names a group of VLANs.
_Avoid_: Group, zone, address list (that is how the router stores it)

**Flow**:
A statement that something may be reached, for one purpose, on stated protocols and ports. A flow only ever allows, and never overrides a guard.
_Avoid_: Allow rule

**Inbound flow**:
What others may reach on a VLAN. Traffic between two VLANs is always an inbound flow of the one it goes to.

**Outbound flow**:
What a VLAN may reach on the internet or on the router. Never another VLAN.

**Guard**:
A block that no flow can override, such as the DMZ never reaching another VLAN. An exception to a guard is written by hand, never as a flow.
_Avoid_: Drop rule
