from ipaddress import IPv4Network

from ansible.errors import AnsibleFilterError


def firewall_plan(vlans, dhcp_plan, wan_interfaces):
    try:
        zones = {}
        networks = {entry["interface"]: entry for entry in dhcp_plan["configured"]}
        for vlan in vlans:
            if "firewall" not in vlan:
                continue
            firewall = vlan["firewall"]
            name = firewall["name"]
            if not isinstance(name, str) or not name.strip() or name in ("internet", "any", "router") or name in zones:
                raise ValueError(f"Invalid or duplicate firewall zone: {name}")
            if not isinstance(firewall["management_access"], bool):
                raise ValueError(f"management_access must be a boolean for {name}")
            if not isinstance(firewall["rules"], list):
                raise ValueError(f"Firewall rules must be a list for {name}")
            if vlan["interface"] not in networks:
                raise ValueError(f"Firewall zone {name} requires a configured VLAN network")
            zones[name] = (firewall, networks[vlan["interface"]])

        rules = []

        def add(chain, label, arguments):
            rules.append({"chain": chain, "label": label, "arguments": ["chain=" + chain] + arguments})

        for chain in ("input", "forward"):
            add(chain, chain + " established and related", ["action=accept", "connection-state=established,related", "comment=automatic established related"])
            add(chain, chain + " invalid", ["action=drop", "connection-state=invalid", "comment=automatic drop invalid"])

        for management in dhcp_plan["management"]:
            interface = "in-interface=" + management["interface"]
            add("input", "management " + management["interface"], ["action=accept", interface, "src-address=" + management["network"], "comment=automatic management"])
            add("input", "management DHCP " + management["interface"], ["action=accept", interface, "protocol=udp", "src-port=68", "dst-port=67", "comment=automatic management DHCP"])

        for wan in wan_interfaces:
            add("input", "WAN DHCP " + wan, ["action=accept", "in-interface=" + wan, "protocol=udp", "src-port=67", "dst-port=68", "comment=automatic WAN DHCP"])

        for name, (firewall, network) in zones.items():
            interface = network["interface"]
            for protocol in ("udp", "tcp"):
                add("input", interface + " DNS " + protocol, ["action=accept", "in-interface=" + interface, "src-address=" + network["network"], "protocol=" + protocol, "dst-port=53", "comment=automatic VLAN DNS"])
            add("input", interface + " DHCP", ["action=accept", "in-interface=" + interface, "protocol=udp", "src-port=68", "dst-port=67", "comment=automatic VLAN DHCP"])
            if firewall["management_access"]:
                for management in dhcp_plan["management"]:
                    add("forward", "management to " + interface, ["action=accept", "in-interface=" + management["interface"], "src-address=" + management["network"], "out-interface=" + interface, "dst-address=" + network["network"], "comment=automatic management to VLAN"])

        rule_names = set()
        for name, (firewall, network) in zones.items():
            for rule in firewall["rules"]:
                label, source, destination, action = rule["name"], rule["source"], rule["destination"], rule["action"]
                if not isinstance(label, str) or not label.strip() or label in rule_names:
                    raise ValueError(f"Invalid or duplicate firewall rule name: {label}")
                rule_names.add(label)
                enabled = rule.get("enabled", True)
                if not isinstance(enabled, bool):
                    raise ValueError(f"enabled must be a boolean for {label}")
                if action not in ("accept", "drop", "reject"):
                    raise ValueError(f"Invalid action for {label}: {action}")
                if source["zone"] != name:
                    raise ValueError(f"Rule {label} source must match its VLAN firewall zone {name}")
                dst_zone = destination["zone"]
                if dst_zone not in ("internet", "any", "router") and dst_zone not in zones:
                    raise ValueError(f"Unknown destination zone for {label}: {dst_zone}")
                protocol = rule.get("protocol")
                ports = rule.get("destination_port")
                if protocol is not None and protocol not in ("tcp", "udp"):
                    raise ValueError(f"Invalid protocol for {label}")
                if "destination_port" in rule and (
                    not isinstance(ports, list)
                    or not ports
                    or protocol not in ("tcp", "udp")
                    or any(not isinstance(port, int) or isinstance(port, bool) or not 1 <= port <= 65535 for port in ports)
                ):
                    raise ValueError(f"Invalid destination ports for {label}")

                src_network = IPv4Network(network["network"])
                src_addresses = source.get("address", [str(src_network)])
                if not isinstance(src_addresses, list) or not src_addresses:
                    raise ValueError(f"Source addresses must be a non-empty list for {label}")
                for src_address in src_addresses:
                    if not isinstance(src_address, str) or not IPv4Network(src_address, strict=False).subnet_of(src_network):
                        raise ValueError(f"Invalid source address for {label}: {src_address}")
                dst_address = destination.get("address")
                if dst_zone not in ("internet", "any", "router"):
                    dst_network = IPv4Network(zones[dst_zone][1]["network"])
                    if "address" not in destination:
                        dst_address = str(dst_network)
                    if dst_address is None:
                        if enabled:
                            raise ValueError(f"Destination address is required for {label}")
                    elif not IPv4Network(dst_address, strict=False).subnet_of(dst_network):
                        raise ValueError(f"Invalid destination address for {label}")
                elif dst_address is not None:
                    IPv4Network(dst_address, strict=False)
                if not enabled:
                    continue
                outputs = wan_interfaces if dst_zone == "internet" else (
                    [None] if dst_zone in ("any", "router") else [zones[dst_zone][1]["interface"]]
                )
                for src_address in src_addresses:
                    for output in outputs:
                        args = ["action=" + action, "in-interface=" + network["interface"], "src-address=" + src_address]
                        if output is not None:
                            args.append("out-interface=" + output)
                        if dst_address is not None:
                            args.append("dst-address=" + str(dst_address))
                        if protocol is not None:
                            args.append("protocol=" + protocol)
                        if ports is not None:
                            args.append("dst-port=" + ",".join(str(port) for port in ports))
                        args.append("comment=manual " + label)
                        rule_label = label + " to " + output if output is not None else label
                        if len(src_addresses) > 1:
                            rule_label += " from " + src_address
                        add("input" if dst_zone == "router" else "forward", rule_label, args)

        for chain in ("input", "forward"):
            add(chain, chain + " default drop", ["action=drop", "comment=automatic " + chain + " default drop"])
        return rules
    except (KeyError, TypeError, ValueError) as exc:
        raise AnsibleFilterError(f"Cannot prepare firewall configuration: {exc}") from exc


class FilterModule:
    def filters(self):
        return {"mikrotik_firewall_plan": firewall_plan}
