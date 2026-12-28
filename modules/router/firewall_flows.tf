# --- Flows ---------------------------------------------------------------------
# Turns `flows` into filter rules. A flow says who may reach what; the interfaces, chain, position
# and name of its rules are worked out here.
#
# Every flow sits at `flow_order`: below all handwritten guards, so that it can't override one, and
# above the final drop of each chain. Flows only accept, so their order among themselves is irrelevant.

locals {
  flow_order = 5000

  inventory_hosts = merge([
    for network, hosts in var.inventory.hosts : {
      for name, host in hosts : "${network}/${name}" => merge(host, { network = network })
    }
  ]...)

  # The networks each tag has hosts on
  tag_networks = {
    for tag in keys(var.inventory.tags) :
    tag => distinct([for host in local.inventory_hosts : host.network if contains(host.tags, tag)])
  }

  # Everything an inbound flow can come from, as the places it can come in from. Rules match on the
  # interface as well as the address, so a tag has one place for each network it has hosts on.
  flow_sources = merge(
    { internet = [{ interface = var.wan.name, address = null, address_list = null }] },
    {
      for network in keys(var.inventory.hosts) :
      network => [{ interface = network, address = null, address_list = null }]
    },
    {
      for name, host in local.inventory_hosts :
      name => [{ interface = host.network, address = host.ip, address_list = null }]
    },
    {
      for tag, networks in local.tag_networks :
      tag => [for network in networks : { interface = network, address = null, address_list = tag }]
    },
    # The handwritten address lists hold addresses that aren't ours, so those are on the internet
    {
      for list in keys(var.firewall.address_lists) :
      list => [{ interface = var.wan.name, address = null, address_list = list }]
    },
  )

  # Everything an outbound flow can go to. A null interface is the router itself.
  flow_exits = merge(
    {
      internet = { interface = var.wan.name, address = null, address_list = null }
      router   = { interface = null, address = null, address_list = null }
    },
    {
      for list in keys(var.firewall.address_lists) :
      list => { interface = var.wan.name, address = null, address_list = list }
    },
  )

  # What a flow can name inside its own VLAN: a host or a tag there, by its short name. The empty
  # name is the whole VLAN.
  flow_members = {
    for network, hosts in var.inventory.hosts : network => merge(
      { "" = { interface = network, address = null, address_list = null } },
      { for name, host in hosts : name => { interface = network, address = host.ip, address_list = null } },
      {
        for tag, networks in local.tag_networks :
        tag => { interface = network, address = null, address_list = tag } if contains(networks, network)
      },
    )
  }

  flow_list = concat(
    flatten([
      for network, flows in var.flows : [
        for name, flow in flows.inbound : [
          for source in flow.from : [
            for place in local.flow_sources[source] : {
              name = join("-", concat(
                [network, "in", name, "from", replace(source, "/", "-")],
                length(local.flow_sources[source]) > 1 ? ["on", place.interface] : [],
              ))
              comment = "${network} in: ${flow.why}"
              allow   = flow.allow
              from    = place
              to      = local.flow_members[network][flow.to]
            }
          ]
        ]
      ]
    ]),
    flatten([
      for network, flows in var.flows : [
        for name, flow in flows.outbound : {
          name    = "${network}-out-${name}"
          comment = "${network} out: ${flow.why}"
          allow   = flow.allow
          from    = local.flow_members[network][flow.from]
          to      = local.flow_exits[flow.to]
        }
      ]
    ]),
  )

  # One rule per protocol, in the shape of `firewall.filter_rules`. A null protocol or port matches
  # everything. Two rules with the same name are an error.
  flow_rules = {
    for rule in flatten([
      for flow in local.flow_list : [
        for allowed in concat(
          flow.allow.any ? [{ name = "any", protocol = null, ports = null }] : [],
          [
            for protocol, ports in { tcp = flow.allow.tcp, udp = flow.allow.udp } :
            { name = protocol, protocol = protocol, ports = contains(ports, "any") ? null : join(",", ports) } if length(ports) > 0
          ],
          flow.allow.icmp ? [{ name = "icmp", protocol = "icmp", ports = null }] : [],
          ) : {
          name             = "${flow.name}-${allowed.name}"
          comment          = flow.comment
          chain            = flow.to.interface == null ? "input" : "forward"
          protocol         = allowed.protocol
          dst_port         = allowed.ports
          in_interface     = flow.from.interface
          src_address      = flow.from.address
          src_address_list = flow.from.address_list
          out_interface    = flow.to.interface
          dst_address      = flow.to.address
          dst_address_list = flow.to.address_list
        }
      ]
      ]) : rule.name => merge(rule, {
      action             = "accept"
      order              = local.flow_order
      connection_state   = null
      in_interface_list  = null
      out_interface_list = null
      src_port           = null
      hw_offload         = null
      log                = null
      log_prefix         = null
      jump_target        = null
    })
  }
}
