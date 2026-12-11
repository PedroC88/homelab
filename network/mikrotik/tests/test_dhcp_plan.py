import importlib.util
from pathlib import Path
import unittest

from ansible.errors import AnsibleFilterError


plugin_path = Path(__file__).resolve().parents[1] / "ansible/playbooks/filter_plugins/dhcp_plan.py"
spec = importlib.util.spec_from_file_location("dhcp_plan", plugin_path)
plugin = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plugin)


class DhcpPoolStateTests(unittest.TestCase):
    def plan(self, lines):
        return plugin.dhcp_plan(
            lines,
            [{"interface": "ether5", "ip_address": "192.168.88.1/24"}],
            [],
            ["1.1.1.1"],
        )

    def test_empty_next_pool_is_accepted_for_unprotected_pool(self):
        plan = self.plan(["ANSIBLE_POOL|*1|dhcp_pool0|"])
        self.assertEqual(plan["pools"], ["*1"])

    def test_empty_next_pool_ends_management_pool_chain(self):
        plan = self.plan([
            "ANSIBLE_SERVER|*2|management|ether5|management-pool",
            "ANSIBLE_MANAGEMENT_SERVER|*2",
            "ANSIBLE_POOL|*1|management-pool|",
            "ANSIBLE_POOL|*3|other|",
        ])
        self.assertEqual(plan["servers"], [])
        self.assertEqual(plan["pools"], ["*3"])

    def test_invalid_pool_fields_still_fail(self):
        for line in (
            "ANSIBLE_POOL||dhcp_pool0|",
            "ANSIBLE_POOL|*1||",
            "ANSIBLE_POOL|*1|dhcp_pool0",
            "ANSIBLE_POOL|*1|dhcp_pool0||extra",
        ):
            with self.subTest(line=line), self.assertRaises(AnsibleFilterError):
                self.plan([line])

    def test_empty_required_fields_of_other_records_still_fail(self):
        with self.assertRaises(AnsibleFilterError):
            self.plan(["ANSIBLE_SERVER|*2|management|ether5|"])

    def test_upstream_dns_must_be_nonempty_and_valid(self):
        for servers in ([], ["not-an-ip"]):
            with self.subTest(servers=servers), self.assertRaises(AnsibleFilterError):
                plugin.dhcp_plan([], [], [], servers)

    def test_management_firewall_network_comes_from_interface_address(self):
        plan = plugin.dhcp_plan(
            [],
            [{"interface": "ether5", "ip_address": "192.168.88.1/24", "network": "10.0.0.0"}],
            [],
            ["1.1.1.1"],
        )
        self.assertEqual(plan["management"], [{"interface": "ether5", "network": "192.168.88.0/24"}])

    def test_bridges_without_dhcp_are_omitted_from_configuration(self):
        bridges = [{"name": "no-dhcp", "ports": ["ether2"]}]
        plan = plugin.dhcp_plan([], [], bridges, ["1.1.1.1"])
        self.assertEqual(plan["configured"], [])

    def test_only_bridges_with_dhcp_receive_gateway_and_dhcp_plan(self):
        bridges = [
            {"name": "no-dhcp", "ports": ["ether2"]},
            {"name": "clients", "ports": ["ether3"], "dhcp_server": {
                "interface": "clients",
                "lease_time": "1h",
                "network": "192.168.4.0/24",
                "default_gateway": "192.168.4.1",
                "address_pools": ["192.168.4.20-192.168.4.100"],
            }},
        ]
        plan = plugin.dhcp_plan([], [], bridges, ["1.1.1.1"])
        self.assertEqual(len(plan["configured"]), 1)
        self.assertEqual(plan["configured"][0]["interface"], "clients")
        self.assertEqual(plan["configured"][0]["gateway"], "192.168.4.1")
        self.assertEqual(plan["configured"][0]["address"], "192.168.4.1/24")

    def test_explicit_invalid_dhcp_configuration_still_fails(self):
        for invalid in (None, {}, "invalid"):
            with self.subTest(dhcp_server=invalid), self.assertRaises(AnsibleFilterError):
                plugin.dhcp_plan([], [], [{"name": "bridge", "dhcp_server": invalid}], ["1.1.1.1"])

    def test_vlan_dhcp_uses_vlan_interface_and_gateway(self):
        vlan = {"id": 4, "interface": "vlan4-secure", "dhcp_server": {
            "lease_time": "1h",
            "network": "192.168.4.0/24",
            "default_gateway": "192.168.4.1",
            "address_pools": ["192.168.4.20-192.168.4.80"],
        }}
        plan = plugin.dhcp_plan([], [], [{"name": "lan"}], ["1.1.1.1"], [vlan])
        self.assertEqual(plan["configured"][0]["interface"], "vlan4-secure")
        self.assertEqual(plan["configured"][0]["gateway"], "192.168.4.1")
        self.assertEqual(plan["configured"][0]["address"], "192.168.4.1/24")
        self.assertNotIn("interface", vlan["dhcp_server"])

    def test_vlan_without_dhcp_is_skipped(self):
        plan = plugin.dhcp_plan([], [], [], ["1.1.1.1"], [{"interface": "vlan4"}])
        self.assertEqual(plan["configured"], [])

    def test_vlan_dhcp_cannot_overlap_bridge_dhcp(self):
        dhcp = {"lease_time": "1h", "network": "192.168.4.0/24",
                "default_gateway": "192.168.4.1", "address_pools": ["192.168.4.20-192.168.4.80"]}
        with self.assertRaises(AnsibleFilterError):
            plugin.dhcp_plan([], [], [{"name": "lan", "dhcp_server": {**dhcp, "interface": "lan"}}],
                             ["1.1.1.1"], [{"interface": "vlan4", "dhcp_server": dhcp}])

    def test_wan_overlap_is_rejected_for_bridge_and_vlan_networks(self):
        dhcp = {"lease_time": "1h", "network": "192.168.4.0/24",
                "default_gateway": "192.168.4.1", "address_pools": ["192.168.4.20-192.168.4.80"]}
        for bridges, vlans in (
            ([{"name": "lan", "dhcp_server": {**dhcp, "interface": "lan"}}], []),
            ([], [{"interface": "vlan4", "dhcp_server": dhcp}]),
        ):
            for wan_address in ("192.168.4.5/24", "192.168.4.129/25", "192.168.5.1/23"):
                with self.subTest(wan_address=wan_address, bridges=bridges), self.assertRaisesRegex(AnsibleFilterError, "WAN.*ether1"):
                    plugin.dhcp_plan([f"ANSIBLE_ADDRESS|*1|ether1|{wan_address}"], [], bridges,
                                     ["1.1.1.1"], vlans, ["ether1"])

    def test_management_network_overlap_with_wan_is_rejected(self):
        with self.assertRaisesRegex(AnsibleFilterError, "WAN.*ether1"):
            plugin.dhcp_plan(["ANSIBLE_ADDRESS|*1|ether1|192.168.88.2/24"],
                             [{"interface": "ether5", "ip_address": "192.168.88.1/24"}],
                             [], ["1.1.1.1"], [], ["ether1"])

    def test_all_wan_addresses_are_checked_and_missing_wan_is_reported(self):
        dhcp = {"lease_time": "1h", "network": "192.168.4.0/24",
                "default_gateway": "192.168.4.1", "address_pools": ["192.168.4.20-192.168.4.80"]}
        vlan = {"interface": "vlan4", "dhcp_server": dhcp}
        addresses = ["ANSIBLE_ADDRESS|*1|ether1|10.0.0.2/24",
                     "ANSIBLE_ADDRESS|*2|ether1|192.168.4.2/24"]
        with self.assertRaisesRegex(AnsibleFilterError, "WAN.*ether1"):
            plugin.dhcp_plan(addresses, [], [], ["1.1.1.1"], [vlan], ["ether1", "ether2"])
        plan = plugin.dhcp_plan(addresses[:1], [], [], ["1.1.1.1"], [vlan], ["ether1", "ether2"])
        self.assertEqual(plan["wan_without_addresses"], ["ether2"])

    def test_non_wan_addresses_are_not_treated_as_wan_subnets(self):
        plan = plugin.dhcp_plan(["ANSIBLE_ADDRESS|*1|lan|192.168.4.1/24"], [], [],
                                ["1.1.1.1"], [], ["ether1"])
        self.assertEqual(plan["wan_without_addresses"], ["ether1"])

    def test_invalid_wan_address_fails_preflight(self):
        with self.assertRaises(AnsibleFilterError):
            plugin.dhcp_plan(["ANSIBLE_ADDRESS|*1|ether1|invalid"], [], [], ["1.1.1.1"], [], ["ether1"])

    def test_overlap_error_identifies_both_subnets_and_interfaces(self):
        dhcp = {"lease_time": "1h", "network": "192.168.4.0/24",
                "default_gateway": "192.168.4.1", "address_pools": ["192.168.4.20-192.168.4.80"]}
        with self.assertRaisesRegex(AnsibleFilterError, r"192\.168\.4\.0/24 on vlan4 overlaps WAN ether1 subnet 192\.168\.4\.128/25"):
            plugin.dhcp_plan(["ANSIBLE_ADDRESS|*1|ether1|192.168.4.129/25"], [], [],
                             ["1.1.1.1"], [{"interface": "vlan4", "dhcp_server": dhcp}], ["ether1"])

    def test_second_wan_is_checked(self):
        with self.assertRaisesRegex(AnsibleFilterError, "WAN.*ether2"):
            plugin.dhcp_plan(["ANSIBLE_ADDRESS|*1|ether1|10.0.0.2/24",
                              "ANSIBLE_ADDRESS|*2|ether2|192.168.88.2/24"],
                             [{"interface": "ether5", "ip_address": "192.168.88.1/24"}],
                             [], ["1.1.1.1"], [], ["ether1", "ether2"])


if __name__ == "__main__":
    unittest.main()
