from ipaddress import IPv4Address, IPv4Interface, IPv4Network

from ansible.errors import AnsibleFilterError


def dhcp_plan(lines, management, bridges, dns_servers, vlans=None, wan_interfaces=None):
    try:
        management_names = {item["interface"] for item in management}
        management_networks = [IPv4Interface(item["ip_address"]).network for item in management]
        if not dns_servers:
            raise ValueError("Upstream DNS servers must be specified")
        for dns in dns_servers:
            IPv4Address(dns)

        servers, pools, networks, addresses, management_servers = [], [], [], [], []
        targets = {
            "ANSIBLE_SERVER": (servers, 4),
            "ANSIBLE_POOL": (pools, 3),
            "ANSIBLE_NETWORK": (networks, 2),
            "ANSIBLE_ADDRESS": (addresses, 3),
            "ANSIBLE_MANAGEMENT_SERVER": (management_servers, 1),
        }
        for line in lines:
            parts = line.split("|")
            if parts[0] in targets:
                target, count = targets[parts[0]]
                required = parts[1:-1] if parts[0] == "ANSIBLE_POOL" else parts[1:]
                if len(parts) != count + 1 or not all(required):
                    raise ValueError(f"Invalid router state: {line}")
                target.append(parts[1:])

        wan_interfaces = wan_interfaces or []
        wan_networks = []
        for _, interface, address in addresses:
            if interface in wan_interfaces:
                wan_networks.append((interface, IPv4Interface(address).network))
        wan_with_addresses = {interface for interface, _ in wan_networks}
        for item, network in zip(management, management_networks):
            for interface, wan_network in wan_networks:
                if network.overlaps(wan_network):
                    raise ValueError(
                        f"Management subnet {network} on {item['interface']} overlaps WAN {interface} subnet {wan_network}"
                    )

        management_server_ids = {row[0] for row in management_servers}
        if not management_server_ids.issubset({row[0] for row in servers}):
            raise ValueError("Management DHCP server snapshot is inconsistent")
        if any(interface in management_names and identifier not in management_server_ids for identifier, _, interface, _ in servers):
            raise ValueError("Management DHCP server was not identified by the router")
        pool_by_name = {name: (identifier, next_pool) for identifier, name, next_pool in pools}
        pool_names_by_id = {identifier: name for identifier, name, _ in pools}
        protected_pools = set()
        for identifier, _, _, pool in servers:
            if identifier not in management_server_ids or pool in ("none", "static-only"):
                continue
            visited = set()
            while pool not in ("none", ""):
                pool = pool_names_by_id.get(pool, pool)
                if pool in visited or pool not in pool_by_name:
                    raise ValueError(f"Management pool chain is cyclic or missing pool {pool}")
                visited.add(pool)
                protected_pools.add(pool)
                pool = pool_by_name[pool][1]

        protected_networks = set()
        for identifier, address in networks:
            network = IPv4Network(address, strict=False)
            if any(network.overlaps(management_network) for management_network in management_networks):
                protected_networks.add(identifier)

        configured_networks = []
        configured = []
        interfaces = list(bridges)
        for vlan in vlans or []:
            if "dhcp_server" in vlan:
                interfaces.append({
                    "name": vlan["interface"],
                    "dhcp_server": {**vlan["dhcp_server"], "interface": vlan["interface"]},
                })
        for bridge in interfaces:
            if "dhcp_server" not in bridge:
                continue
            name, dhcp = bridge["name"], bridge["dhcp_server"]
            if dhcp["interface"] != name:
                raise ValueError(f"DHCP interface must match bridge {name}")
            lease_time = dhcp["lease_time"]
            if not isinstance(lease_time, str) or not lease_time.strip():
                raise ValueError(f"DHCP lease time must be specified for {name}")
            subnet = IPv4Network(dhcp["network"], strict=True)
            gateway = IPv4Address(dhcp["default_gateway"])
            if any(subnet.overlaps(other) for other in management_networks + configured_networks):
                raise ValueError(f"DHCP subnet {subnet} overlaps another configured or management subnet")
            for interface, wan_network in wan_networks:
                if subnet.overlaps(wan_network):
                    raise ValueError(f"DHCP subnet {subnet} on {name} overlaps WAN {interface} subnet {wan_network}")
            if gateway not in subnet or gateway in (subnet.network_address, subnet.broadcast_address):
                raise ValueError(f"Invalid gateway {gateway} for {subnet}")
            ranges = dhcp["address_pools"]
            if not ranges:
                raise ValueError(f"No address pool ranges for {name}")
            parsed_ranges = []
            for value in ranges:
                start, end = (IPv4Address(part) for part in value.split("-"))
                if start > end or start not in subnet or end not in subnet or start == subnet.network_address or end == subnet.broadcast_address or start <= gateway <= end:
                    raise ValueError(f"Invalid pool range {value} for {subnet}")
                if any(start <= previous_end and end >= previous_start for previous_start, previous_end in parsed_ranges):
                    raise ValueError(f"Overlapping pool range {value} for {subnet}")
                parsed_ranges.append((start, end))
            pool_name = f"{name}-pool"
            if pool_name in protected_pools or any(server_name == name and identifier in management_server_ids for identifier, server_name, _, _ in servers):
                raise ValueError(f"DHCP name for {name} conflicts with management DHCP")
            address = f"{gateway}/{subnet.prefixlen}"
            matching = [(identifier, interface) for identifier, interface, value in addresses if value == address]
            if len(matching) > 1 or any(interface in management_names for _, interface in matching):
                raise ValueError(f"Gateway address {address} conflicts with an existing address")
            configured.append({
                "interface": name,
                "network": str(subnet),
                "gateway": str(gateway),
                "address": address,
                "address_id": matching[0][0] if matching else "",
                "address_interface": matching[0][1] if matching else "",
                "pool": pool_name,
                "ranges": ",".join(ranges),
                "lease_time": lease_time,
            })
            configured_networks.append(subnet)

        return {
            "servers": [identifier for identifier, _, _, _ in servers if identifier not in management_server_ids],
            "pools": [identifier for identifier, name, _ in pools if name not in protected_pools],
            "networks": [identifier for identifier, _ in networks if identifier not in protected_networks],
            "management": [
                {"interface": item["interface"], "network": str(network)}
                for item, network in zip(management, management_networks)
            ],
            "configured": configured,
            "wan_without_addresses": [interface for interface in wan_interfaces if interface not in wan_with_addresses],
        }
    except (KeyError, TypeError, ValueError) as exc:
        raise AnsibleFilterError(f"Cannot prepare DHCP configuration: {exc}") from exc


class FilterModule:
    def filters(self):
        return {"mikrotik_dhcp_plan": dhcp_plan}
