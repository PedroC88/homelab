from ansible.errors import AnsibleFilterError


def vlan_plan(vlans, bridges, reserved_interfaces):
    try:
        if not isinstance(vlans, list):
            raise ValueError("VLANs must be a list")
        bridge_ports = {bridge["name"]: set(bridge["ports"]) for bridge in bridges}
        names = set(bridge_ports) | set(reserved_interfaces)
        ids = set()
        trunks = set()
        access = {}
        filtered_bridges = set()
        for vlan in vlans:
            vlan_id, interface, bridge = vlan["id"], vlan["interface"], vlan["bridge"]
            if not isinstance(vlan_id, int) or isinstance(vlan_id, bool) or not 1 <= vlan_id <= 4094:
                raise ValueError(f"Invalid VLAN ID: {vlan_id}")
            if not isinstance(interface, str) or not interface or interface in names:
                raise ValueError(f"Invalid or duplicate VLAN interface: {interface}")
            if bridge not in bridge_ports:
                raise ValueError(f"Unknown VLAN bridge: {bridge}")
            if vlan_id in ids:
                raise ValueError(f"Duplicate VLAN ID {vlan_id}")
            names.add(interface)
            ids.add(vlan_id)
            filtered_bridges.add(bridge)
            tagged, untagged = vlan["tagged_ports"], vlan["untagged_ports"]
            if not isinstance(tagged, list) or not isinstance(untagged, list):
                raise ValueError("VLAN tagged_ports and untagged_ports must be lists")
            if len(set(tagged)) != len(tagged) or len(set(untagged)) != len(untagged):
                raise ValueError(f"Duplicate ports in VLAN {vlan_id}")
            if set(tagged) & set(untagged) or set(tagged) - (bridge_ports[bridge] | {bridge}) or set(untagged) - bridge_ports[bridge]:
                raise ValueError(f"Invalid tagged or untagged port in VLAN {vlan_id}")
            if bridge not in tagged:
                raise ValueError(f"Bridge {bridge} must be tagged in VLAN {vlan_id} for the VLAN interface")
            trunks.update(tagged)
            for port in untagged:
                if port in access:
                    raise ValueError(f"Access port {port} belongs to multiple VLANs")
                access[port] = vlan_id
        if trunks & set(access):
            raise ValueError("A port cannot be both a trunk and an access port")
        for bridge in filtered_bridges:
            if bridge_ports[bridge] - trunks - set(access):
                raise ValueError(f"Every port on VLAN-filtered bridge {bridge} must be assigned to a VLAN")
        return {
            "bridges": sorted(filtered_bridges),
            "trunks": sorted(trunks - filtered_bridges),
            "access": [{"interface": port, "pvid": vlan_id} for port, vlan_id in sorted(access.items())],
        }
    except (KeyError, TypeError, ValueError) as exc:
        raise AnsibleFilterError(f"Cannot prepare VLAN configuration: {exc}") from exc


class FilterModule:
    def filters(self):
        return {"mikrotik_vlan_plan": vlan_plan}
